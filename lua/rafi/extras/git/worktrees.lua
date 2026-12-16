-- Create, delete and switch Git worktrees, where your worktree CLI puts them
local pack = require('rafi.pack')

---Trimmed stdout of a successful command, or nil.
---@param cmd string[]
---@return string?
local function run(cmd)
	local ok, out = pcall(function()
		return vim.system(cmd, { text = true, stdin = false }):wait()
	end)
	if not ok or out.code ~= 0 then
		return nil
	end
	local stdout = vim.trim(out.stdout or '')
	return stdout ~= '' and stdout or nil
end

---Expand a leading ~ and resolve a relative path against root.
---@param path string
---@param root string
---@param tilde? boolean false keeps ~ literal, like wtp
local function absolute(path, root, tilde)
	if tilde ~= false and (path == '~' or vim.startswith(path, '~/')) then
		path = vim.env.HOME .. path:sub(2)
	end
	if path:sub(1, 1) ~= '/' then
		path = root .. '/' .. path
	end
	return vim.fs.normalize(path, { expand_env = false })
end

---@param branch string
---@param chars string Lua pattern class of characters that become -
local function sanitize(branch, chars)
	return (branch:gsub(chars, '-'))
end

---Where each worktree CLI puts a new worktree for a branch, in priority order.
---`root` is the main worktree (or the bare repo). Each follows the tool's
---own config, from its source. Returns nil when the path can't be found.
---@type { exe: string, path: fun(branch: string, root: string): string? }[]
local tools = {
	{
		-- worktrunk renders the template itself: the per-project override in
		-- the user config wins over the user, then system `worktree-path`.
		exe = 'wt',
		path = function(branch)
			local json = run({ 'wt', 'config', 'show', '--format', 'json' })
			local ok, cfg = pcall(vim.json.decode, json or '')
			if not ok then
				return nil
			end
			local user = vim.tbl_get(cfg, 'user', 'config') or {}
			local id = vim.tbl_get(cfg, 'project', 'identifier') or ''
			local template = vim.tbl_get(user, 'projects', id, 'worktree-path')
				or user['worktree-path']
				or vim.tbl_get(cfg, 'system', 'config', 'worktree-path')
				or '{{ repo_path }}/../{{ repo }}.{{ branch | sanitize }}'
			local out = run({
				'wt',
				'step',
				'eval',
				('{{ repo_path }}\n{%% set branch = %s %%}%s'):format(
					vim.json.encode(branch),
					template
				),
			})
			local repo_path, path = (out or ''):match('^(.-)\n(.+)$')
			return path and absolute(path, repo_path)
		end,
	},
	{
		exe = 'workmux',
		path = function(branch)
			local out = run({ 'workmux', 'add', branch, '--dry-run' })
			return out and out:match('Worktree:%s*([^\n]-)%s*\n')
		end,
	},
	{
		-- git-worktree-runner: `gtr.*` in the repo's git config, then
		-- `.gtrconfig` in the main worktree, then global git config, then env.
		exe = 'git-gtr',
		path = function(branch, root)
			local function cfg(key, env)
				return run({ 'git', 'config', '--local', '--get', 'gtr.' .. key })
					or run({ 'git', 'config', '-f', root .. '/.gtrconfig', '--get', key })
					or run({ 'git', 'config', '--get', 'gtr.' .. key })
					or vim.env[env]
			end
			local dir = cfg('worktrees.dir', 'GTR_WORKTREES_DIR')
				or ('../%s-worktrees'):format(vim.fs.basename(root))
			local name =
				sanitize(branch, '[/\\ :*?"<>|#]'):gsub('^%-+', ''):gsub('%-+$', '')
			local prefix = cfg('worktrees.prefix', 'GTR_WORKTREES_PREFIX') or ''
			return absolute(dir, root) .. '/' .. prefix .. name
		end,
	},
	{
		-- git-wt keeps the branch's slashes as nested directories.
		exe = 'git-wt',
		path = function(branch, root)
			local all = run({ 'git', 'config', '--get-all', 'wt.basedir' })
			local dir = all and all:match('([^\n]*)$') or '.wt'
			dir = dir:gsub('{gitroot}', vim.fs.basename(root))
			return absolute(dir, root) .. '/' .. branch
		end,
	},
	{
		-- wtp reads only `defaults.base_dir` in `.wtp.yml`, and keeps the
		-- branch's slashes as nested directories.
		exe = 'wtp',
		path = function(branch, root)
			local dir = '../worktrees'
			local ok, lines = pcall(vim.fn.readfile, root .. '/.wtp.yml')
			for _, line in ipairs(ok and lines or {}) do
				local value = line:match('^%s+base_dir:%s*(.-)%s*$')
				if value and value ~= '' then
					dir = value:gsub('^["\'](.*)["\']$', '%1')
					break
				end
			end
			return absolute(dir, root, false) .. '/' .. branch
		end,
	},
	{
		-- gwq names worktrees after the origin remote and fails without one.
		-- Its relative basedir resolves from the cwd. Per-repository
		-- `repository_settings` and custom `naming.sanitize_chars` aren't
		-- supported here.
		exe = 'gwq',
		path = function(branch)
			local url = run({ 'git', 'remote', 'get-url', 'origin' })
			if not url then
				return nil
			end
			url = url:gsub('^[%w+.-]+://', ''):gsub('^[^@/]+@', '')
			local host, path = url:match('^([^:/]+)[:/](.+)$')
			local segments = vim.split(path or '', '/', { trimempty = true })
			if #segments < 2 then
				return nil
			end
			local vars = {
				Host = host,
				Owner = segments[1],
				Repository = segments[#segments]:gsub('%.git$', ''),
				Branch = sanitize(branch, '[/\\:*?"<>|]'),
				Path = '',
			}
			vars.Hash = vim.fn
				.sha256(table.concat({ host, vars.Owner, vars.Repository, branch }, '/'))
				:sub(1, 8)
			local default = '{{.Host}}/{{.Owner}}/{{.Repository}}/{{.Branch}}'
			local template = run({ 'gwq', 'config', 'get', 'naming.template' })
				or default
			-- gwq falls back to its default layout when a template fails.
			local name = template:gsub('{{%s*%.(%w+)%s*}}', vars)
			if name:find('{{', 1, true) then
				name = default:gsub('{{%.(%w+)}}', vars)
			end
			local dir = run({ 'gwq', 'config', 'get', 'worktree.basedir' })
				or '~/worktrees'
			return absolute(dir, vim.fn.getcwd()) .. '/' .. name
		end,
	},
}

---Path for a branch's new worktree from the first installed tool, relative
---to worktrees.nvim's `base_path`. Without a tool, the plugin's default.
---@param branch string
---@return string
local function path_template(branch)
	local common = run({
		'git',
		'rev-parse',
		'--path-format=absolute',
		'--git-common-dir',
	}) or ''
	local root = vim.fs.basename(common) == '.git' and vim.fs.dirname(common)
		or common
	for _, tool in ipairs(tools) do
		if vim.fn.executable(tool.exe) == 1 then
			local path = tool.path(branch, root)
			if path then
				-- The plugin joins this to `<git common dir>/..`, so climb from
				-- there to / and descend to the absolute path.
				local git = require('worktrees.git')
				local base = vim.fs.normalize(git.get_git_common_dir() .. '/..')
				local depth = select(2, base:gsub('[^/]+', ''))
				return ('../'):rep(depth) .. path:sub(2)
			end
			vim.notify(
				('Could not find where %s puts worktrees, using %s'):format(
					tool.exe,
					vim.fs.joinpath(vim.fs.dirname(common), branch)
				),
				vim.log.levels.WARN
			)
			break
		end
	end
	return branch
end

local load = pack.once(function()
	vim.pack.add({ 'https://github.com/afonsofrancof/worktrees.nvim' })
	-- Setup creates the real commands, replacing the stubs below.
	require('worktrees').setup({ path_template = path_template })
end)

pack.command(
	{ 'WorktreeCreate', 'WorktreeDelete', 'WorktreeSwitch' },
	load,
	{ desc = 'Manage Git worktrees' }
)

vim.keymap.set('n', '<leader>gw', function()
	load()
	require('worktrees').switch()
end, { desc = 'Git worktree switch' })
vim.keymap.set('n', '<leader>gW', function()
	load()
	require('worktrees').create()
end, { desc = 'Git worktree create' })
