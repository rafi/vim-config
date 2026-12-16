-- Rafi's Neovim config loader
-- https://github.com/rafi/vim-config
-- ===

-- Boots config and holds the rafi.json extras state.

local M = {}

---Add porting hints to an error from a user file that still calls the
---removed `LazyVim` global.
---@param err unknown
---@return string
function M.explain_error(err)
	err = tostring(err)
	if err:find('LazyVim', 1, true) then
		err = err
			.. '\nLazyVim was removed. Use rafi.util.root, rafi.util.pick,'
			.. ' rafi.util.format, rafi.util.lsp, rafi.util.lualine,'
			.. ' rafi.util.icons and rafi.pack.has() instead.'
	end
	return err
end

---Load an optional user file from lua/config/. A missing file is fine.
---Errors inside an existing one are reported instead of swallowed.
---@param mod string
local function load_user(mod)
	local ok, err = pcall(require, mod)
	local file_not_found = type(err) == 'string'
		and err:find(("module '%s' not found"):format(mod), 1, true)
	if not ok and not file_not_found then
		vim.notify(
			('Failed loading %s: %s'):format(mod, M.explain_error(err)),
			vim.log.levels.WARN
		)
	end
end

---Warn about user files only the lazy.nvim version read, so their settings
---aren't silently lost. Repeats on every startup until they're removed.
local function warn_obsolete_files()
	local dir = vim.fn.stdpath('config') .. '/lua/config/'
	local found = vim.tbl_filter(function(file)
		return vim.uv.fs_stat(dir .. file) ~= nil
	end, { 'setup.lua', 'lazy.lua' })
	if #found > 0 then
		vim.notify(
			(
				'lua/config/%s no longer read (lazy.nvim was replaced by '
				.. 'vim.pack). Move what you need elsewhere and delete it.'
			):format(table.concat(found, ', lua/config/')),
			vim.log.levels.WARN
		)
	end
end

---Load a rafi.config module now, turning an error into a warning (via
---MiniMisc.safely), so one broken module doesn't skip the ones after it.
---@param mod string
local function load_rafi(mod)
	require('rafi.pack').now(function()
		require(mod)
	end)
end

---Point vim.F.if_nil and vim.nonnil at one function, so callers of either
---work on every supported Neovim without a warning. Neovim 0.13 renamed
---if_nil to nonnil and warns when if_nil is called, which plugins like
---bufferline.nvim still do. Neovim 0.12 only has if_nil.
local function shim_if_nil()
	if vim.nonnil then
		vim.F.if_nil = vim.nonnil
	else
		---@diagnostic disable-next-line: deprecated
		vim.nonnil = vim.F.if_nil
	end
end

---Load options and autocmds now, keymaps after startup. Each user file in
---lua/config/ loads right after its rafi counterpart, so it can override it.
function M.setup()
	shim_if_nil()
	warn_obsolete_files()
	load_rafi('rafi.config.options')
	load_user('config.options')
	-- Defer clipboard (pbcopy/xsel can be slow). Captured after the user's
	-- options.lua, so their value is the one restored on `later`. Skipped if
	-- something set clipboard in between (a plugin/ file, an extra,
	-- lua/plugins/*.lua or config.autocmds), so that value isn't clobbered.
	local clipboard = vim.opt.clipboard:get()
	vim.opt.clipboard = ''
	require('rafi.pack').later(function()
		if vim.o.clipboard == '' then
			vim.opt.clipboard = clipboard
		end
	end)
	-- Eager, so BufRead/FileType handlers see the argv buffers.
	load_rafi('rafi.config.autocmds')
	load_user('config.autocmds')
	require('rafi.pack').later(function()
		load_rafi('rafi.config.keymaps')
		-- Lets plugin/ files re-apply keys rafi.config.keymaps overrides.
		-- User keymaps load after, so they win over both.
		vim.api.nvim_exec_autocmds('User', { pattern = 'RafiKeymaps' })
		load_user('config.keymaps')
	end)
end

-- Extras and core-plugin state, stored in rafi.json:
-- { "extras": [ "lang.go", … ], "disabled": [ "conform", … ] }

---Extras enabled on a fresh install (no rafi.json and no lazyvim.json).
---@type string[]
M.defaults = {
	'coding.blink',
	'coding.lazydev',
	'coding.mini-ai',
	'coding.mini-pairs',
	'coding.mini-splitjoin',
	'coding.mini-surround',
	'coding.mini-trailspace',
	'coding.ts-comments',
	'colorscheme.morrow',
	'colorscheme.tokyonight',
	'editor.auto-session',
	'editor.dial',
	'editor.grug-far',
	'editor.guess-indent',
	'editor.mini-hipatterns',
	'editor.namu',
	'editor.packman',
	'editor.snacks-explorer',
	'editor.snacks-picker',
	'editor.tmux-navigator',
	'editor.todo-comments',
	'editor.trouble',
	'editor.window-picker',
	'git.committia',
	'git.diffview',
	'git.gitsigns',
	'lang.json',
	'lang.markdown',
	'lang.toml',
	'lang.yaml',
	'treesitter.autotag',
	'treesitter.matchup',
	'treesitter.nvim-treesitter',
	'treesitter.textobjects',
	'ui.bookmarks',
	'ui.bufferline',
	'ui.packcount',
	'ui.which-key',
}

---Renamed extras: old name → new name.
---@type table<string, string>
M.aliases = {
	['lang.kubernetes'] = 'editor.kubectl',
}

---Core files the rest of the config calls into (e.g. the `Snacks` global in
---keymaps and lualine). Listing one in rafi.json `disabled` is ignored with
---a warning, since startup would break without it.
---@type string[]
M.required = { 'snacks' }

---@class rafi.State
---@field extras string[]
---@field disabled string[]

---@type rafi.State?
M._cache = nil

---@return string
function M.json_path()
	return vim.g.rafi_json or (vim.fn.stdpath('config') .. '/rafi.json')
end

---@return rafi.State
local function default_state()
	return { extras = vim.deepcopy(M.defaults), disabled = {} }
end

---Migrate lazyvim.json to rafi.json extras list. Module names from all three
---old extras sources (rafi.plugins.extras, lazyvim.plugins.extras and the
---user's plugins.extras) become `<category>.<name>`. Warn for unknowns.
---@param path string
---@return string[]?
local function migrate_lazyvim(path)
	local ok_read, lines = pcall(vim.fn.readfile, path)
	if not ok_read or #lines == 0 then
		return
	end
	local ok, data = pcall(vim.json.decode, table.concat(lines, '\n'))
	if not ok or type(data) ~= 'table' then
		return
	end
	local extras, skipped = {}, {}
	for _, mod in ipairs(data.extras or {}) do
		local name = mod
			:gsub('^rafi%.plugins%.extras%.', '')
			:gsub('^lazyvim%.plugins%.extras%.', '')
			:gsub('^plugins%.extras%.', '')
		name = M.aliases[name] or name
		if not require('rafi.extras').find(name) then
			table.insert(skipped, mod)
		elseif not vim.list_contains(extras, name) then
			table.insert(extras, name)
		end
	end
	if #skipped > 0 then
		vim.notify(
			(
				'Migrated lazyvim.json to rafi.json, skipped extras with no '
				.. 'vim.pack version: %s\nSee :RafiExtras for what is available.'
			):format(table.concat(skipped, ', ')),
			vim.log.levels.WARN
		)
	end
	return extras
end

---Return a rafi.json field, or default if not a list of strings.
---@param value unknown
---@param field string
---@param default string[]
---@return string[]
local function valid_list(value, field, default)
	if value == nil then
		return vim.deepcopy(default)
	end
	if type(value) == 'table' and vim.islist(value) then
		local all_strings = true
		for _, item in ipairs(value) do
			if type(item) ~= 'string' then
				all_strings = false
				break
			end
		end
		if all_strings then
			return value
		end
	end
	vim.notify(
		("rafi.json field '%s' must be a list of strings, using default: %s"):format(
			field,
			M.json_path()
		),
		vim.log.levels.WARN
	)
	return vim.deepcopy(default)
end

---Drop required core files (M.required) from the `disabled` list, warning
---for each one, so their guards never skip them.
---@param disabled string[]
---@return string[]
local function drop_required(disabled)
	return vim.tbl_filter(function(name)
		if not vim.list_contains(M.required, name) then
			return true
		end
		vim.notify(
			("'%s' is required and can't be disabled, ignoring it in rafi.json"):format(
				name
			),
			vim.log.levels.WARN
		)
		return false
	end, disabled)
end

---Read rafi.json once. Writes it only when missing.
---@return rafi.State
function M.state()
	if M._cache then
		return M._cache
	end
	local path = M.json_path()
	local state = default_state()
	local ok_read, lines = pcall(vim.fn.readfile, path)
	if ok_read and #lines > 0 then
		local ok, data = pcall(vim.json.decode, table.concat(lines, '\n'))
		if ok and type(data) == 'table' then
			state.extras = valid_list(data.extras, 'extras', M.defaults)
			state.disabled = drop_required(valid_list(data.disabled, 'disabled', {}))
		else
			vim.notify(
				('rafi.json is malformed, using defaults: %s'):format(path),
				vim.log.levels.WARN
			)
		end
	end
	if not ok_read or #lines == 0 then
		local lazyvim_json = vim.g.rafi_lazyvim_json
			or (vim.fn.stdpath('config') .. '/lazyvim.json')
		state.extras = migrate_lazyvim(lazyvim_json) or state.extras
		M.save(state)
	end
	for i, name in ipairs(state.extras) do
		state.extras[i] = M.aliases[name] or name
	end
	M._cache = state
	return state
end

---Save rafi.json, re-read so even unknown keys aren't lose.
---@param state rafi.State
function M.save(state)
	local out = {}
	local ok_read, lines = pcall(vim.fn.readfile, M.json_path())
	if ok_read and #lines > 0 then
		local ok, data = pcall(vim.json.decode, table.concat(lines, '\n'))
		if ok and type(data) == 'table' then
			out = data
		end
	end
	out.extras, out.disabled = state.extras, state.disabled
	local ok, json = pcall(vim.json.encode, out, { indent = '  ' })
	if not ok then
		json = vim.json.encode(out)
	end
	-- Avoid writing rafi.json in place, so another Neovim won't get corrupted.
	local path = vim.uv.fs_realpath(M.json_path()) or M.json_path()
	local tmp = ('%s.%d.tmp'):format(path, vim.uv.os_getpid())
	local ok_write, ret = pcall(vim.fn.writefile, vim.split(json, '\n'), tmp)
	local write_ok = ok_write and ret == 0 and vim.uv.fs_rename(tmp, path)
	if not write_ok then
		vim.uv.fs_unlink(tmp)
		vim.notify(
			('Could not write rafi.json, changes will not persist: %s'):format(
				M.json_path()
			),
			vim.log.levels.WARN
		)
	end
	M._cache = state
end

---@param name string
---@return boolean
function M.enabled(name)
	return vim.list_contains(M.state().extras, name)
end

---@param name string Core plugin file name, e.g. 'mason' for plugin/mason.lua
---@return boolean
function M.disabled(name)
	return vim.list_contains(M.state().disabled, name)
end

---Enable or disable an extra and save rafi.json.
---@param name string
---@return boolean enabled
function M.toggle(name)
	local state = vim.deepcopy(M.state())
	local enabled = not vim.list_contains(state.extras, name)
	if enabled then
		table.insert(state.extras, name)
	else
		state.extras = vim.tbl_filter(function(n)
			return n ~= name
		end, state.extras)
	end
	M.save(state)
	return enabled
end

return M
