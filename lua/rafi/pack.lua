-- Lazy-loading helpers for vim.pack plugin files under plugin/
-- https://github.com/rafi/vim-config
-- ===
-- Every plugin/ file can `local pack = require('rafi.pack')` regardless of
-- sourcing order. Triggers wrap MiniMisc.safely(), so errors become
-- warnings. A plugin loaded after its FileType already fired gets that
-- buffer caught up, and command stubs load a plugin on first use.

vim.pack.add({ 'https://github.com/nvim-mini/mini.misc' })
local misc = require('mini.misc')

local M = {}

-- Triggers
-- ===

---Run now, errors become warnings.
---@param f fun()
function M.now(f)
	misc.safely('now', f)
end

local queued = {}

---Run after startup (after the next "now" call). Until VimEnter, calls are
---held back: while vim.pack installs a missing plugin it waits on the event
---loop, which would run MiniMisc's `later` queue before the remaining
---plugin/ files were sourced (e.g. keymaps before snacks).
---@param f fun()
function M.later(f)
	if vim.v.vim_did_enter == 1 then
		misc.safely('later', f)
		return
	end
	if #queued == 0 then
		vim.api.nvim_create_autocmd('VimEnter', {
			once = true,
			callback = function()
				local held = queued
				queued = {}
				for _, held_f in ipairs(held) do
					misc.safely('later', held_f)
				end
			end,
		})
	end
	table.insert(queued, f)
end

---Run once on first event, e.g. 'InsertEnter' or 'CmdlineEnter~/'.
---@param event string
---@param f fun()
function M.on_event(event, f)
	misc.safely('event:' .. event, f)
end

---Run `f` once core keymaps are set (`User RafiKeymaps`, on `later`), for
---maps that must win over rafi.config.keymaps. lua/config/keymaps.lua runs
---after, so a user map still wins.
---@param f fun()
function M.on_keymaps(f)
	vim.api.nvim_create_autocmd('User', {
		pattern = 'RafiKeymaps',
		once = true,
		callback = function()
			f()
		end,
	})
end

-- Filetype catch-up
-- ===

-- Groups refire_filetype() fired while an on_filetype loader ran, so the
-- loader's own re-fire doesn't run them a second time.
---@type table<string, true>?
local refired

-- Runtime dirs a plugin can ship for a filetype, and the built-in FileType
-- group that sources each.
local ft_dirs = {
	ftplugin = 'filetypeplugin',
	indent = 'filetypeindent',
	syntax = 'syntaxset',
}

---@class rafi.pack.FtSnapshot
---@field rtp table<string, true> Paths on 'runtimepath'
---@field autocmds table<string|false, integer> See filetype_autocmds()

---@class rafi.pack.FtChange
---@field groups string[] FileType groups to re-fire, in definition order
---@field reset boolean A FileType autocmd without a group was added
---@field detect boolean An added plugin ships ftdetect/ scripts

---Run the FileType autocmds of `groups` in `buf`, as if `ft` was just set.
---@param buf integer
---@param ft string
---@param groups string[]
local function fire(buf, ft, groups)
	vim.api.nvim_buf_call(buf, function()
		for _, group in ipairs(groups) do
			vim.api.nvim_exec_autocmds(
				'FileType',
				{ group = group, pattern = ft, modeline = false }
			)
		end
	end)
end

---Re-fire FileType for loaded buffers, only for autocmds in `group`. For
---plugins that attach on FileType but load after it already fired.
---@param group string
function M.refire_filetype(group)
	if refired then
		refired[group] = true
	end
	local groups = { group }
	for _, buf in ipairs(vim.api.nvim_list_bufs()) do
		local ft = vim.bo[buf].filetype
		if ft ~= '' and vim.api.nvim_buf_is_loaded(buf) then
			fire(buf, ft, groups)
		end
	end
end

---Number of FileType autocmds per group name, false for those without a
---group. Autocmds defined in Vimscript have no id, so they are counted.
---The second result lists the groups in the order they run.
---@return table<string|false, integer> counts
---@return (string|false)[] order
local function filetype_autocmds()
	local counts, order = {}, {}
	for _, au in ipairs(vim.api.nvim_get_autocmds({ event = 'FileType' })) do
		local group = au.group_name or false
		if not counts[group] then
			counts[group] = 0
			table.insert(order, group)
		end
		counts[group] = counts[group] + 1
	end
	return counts, order
end

---@return rafi.pack.FtSnapshot
local function snapshot()
	local rtp = {}
	for _, path in ipairs(vim.api.nvim_list_runtime_paths()) do
		rtp[path] = true
	end
	return { rtp = rtp, autocmds = (filetype_autocmds()) }
end

---What a loader added since `before` that buffers of `fts` missed: the
---FileType groups that gained autocmds, and the built-in groups that
---source ftplugin, indent and syntax files of runtime paths it added.
---@param before rafi.pack.FtSnapshot
---@param fts string[]
---@param skip table<string, true> Groups the loader already re-fired
---@return rafi.pack.FtChange
local function changes(before, fts, skip)
	local counts, order = filetype_autocmds()
	local change = { groups = {}, reset = false, detect = false }
	local wanted = {}
	for group, count in pairs(counts) do
		if count > (before.autocmds[group] or 0) then
			if group then
				wanted[group] = true
			else
				change.reset = true
			end
		end
	end

	-- Same files `:runtime!` sources for a filetype: <ft>.vim, <ft>_*.vim
	-- and <ft>/*.vim, or .lua. glob() can't nest a '/' inside braces.
	local names = '{' .. table.concat(fts, ',') .. '}'
	local patterns = { names .. '{,_*}.{vim,lua}', names .. '/*.{vim,lua}' }
	for _, path in ipairs(vim.api.nvim_list_runtime_paths()) do
		if not before.rtp[path] then
			change.detect = change.detect
				or vim.uv.fs_stat(path .. '/ftdetect') ~= nil
			-- globpath() splits its path argument on commas.
			local escaped = path:gsub(',', '\\,')
			for dir, group in pairs(ft_dirs) do
				for _, pattern in ipairs(patterns) do
					if vim.fn.globpath(escaped, dir .. '/' .. pattern, true) ~= '' then
						wanted[group] = true
					end
				end
			end
		end
	end

	-- Groups without FileType autocmds, e.g. 'filetypeindent' with indent
	-- off, aren't in `order` and drop out here.
	for _, group in ipairs(order) do
		if group and wanted[group] and not skip[group] then
			table.insert(change.groups, group)
		end
	end
	return change
end

---Catch up loaded buffers on `change`. New ftdetect scripts redetect normal
---buffers that have no filetype or one of `fts`. Others keep theirs until
---their next `:edit`, so a lazy plugin can't re-run FileType everywhere.
---Otherwise buffers of `fts` re-fire the changed groups, or re-set the
---filetype when an autocmd without a group was added, which re-runs every
---FileType autocmd.
---@param fts string[]
---@param change rafi.pack.FtChange
local function catch_up(fts, change)
	if #change.groups == 0 and not change.reset and not change.detect then
		return
	end
	for _, buf in ipairs(vim.api.nvim_list_bufs()) do
		if vim.api.nvim_buf_is_loaded(buf) then
			local ft = vim.bo[buf].filetype
			if
				change.detect
				and vim.bo[buf].buftype == ''
				and (ft == '' or vim.list_contains(fts, ft))
			then
				vim.api.nvim_buf_call(buf, function()
					vim.cmd('filetype detect')
				end)
			elseif vim.list_contains(fts, ft) then
				if change.reset then
					vim.api.nvim_buf_call(buf, function()
						vim.bo.filetype = ft
					end)
				else
					fire(buf, ft, change.groups)
				end
			end
		end
	end
end

---Run an on_filetype loader, then catch up buffers of those filetypes on
---what it added (see changes() and catch_up()).
---@param fts string[]
---@param f fun()
local function load_filetype(fts, f)
	local before = snapshot()
	-- A loader that installs a plugin waits on the event loop, where another
	-- loader can run. Keep the outer loader's record and add to it.
	local outer = refired
	refired = {}
	local ok, err = xpcall(f, debug.traceback)
	local skip = refired
	refired = outer
	if outer then
		for group in pairs(skip) do
			outer[group] = true
		end
	end
	if not ok then
		error(err, 0)
	end
	catch_up(fts, changes(before, fts, skip))
end

---Run once when any of the filetypes is first set, e.g. 'lua' or
---'tex,plaintex'. Exact filetypes only, 'c' does not match 'c.doxygen'.
---Runs on the next tick, then re-fires only what the loader added for open
---buffers of those filetypes (see load_filetype).
---@param filetypes string
---@param f fun()
function M.on_filetype(filetypes, f)
	local fts = vim.split(filetypes, ',', { trimempty = true })
	-- The event trigger deletes its autocmd on first match. The loader runs
	-- a tick later, outside it, so it needs its own safely().
	misc.safely('event:FileType~' .. filetypes, function()
		vim.schedule(function()
			misc.safely('now', function()
				load_filetype(fts, f)
			end)
		end)
	end)
end

-- Loaders
-- ===

---Wrap a plugin loader shared by keys, commands and events, so only its
---first call runs. It counts as loaded before `f` runs, so a loader that
---errors isn't retried on every key. The second return value reports
---that, for expr maps that must not load the plugin themselves.
---@param f fun(...)
---@return fun(...) load
---@return fun(): boolean loaded
function M.once(f)
	local done = false
	return function(...)
		if done then
			return
		end
		done = true
		f(...)
	end, function()
		return done
	end
end

---@class rafi.pack.CommandOpts: vim.api.keyset.user_command
---@field complete? string|fun(arglead: string, line: string, pos: integer): string[]|true

---Define stub user commands that load a plugin on first use and re-run the
---command line against the real command the plugin defines. The stub deletes
---itself before loading, so a load that doesn't define the command reports
---an error instead of calling the stub again forever. The re-run keeps
---modifiers, range or count, bang and arguments. `opts` are the stub's
---command attributes (default `nargs = '*'`). `complete = true` loads the
---plugin on first completion and completes with the real command.
---Derived from lazy.nvim (Apache-2.0), modified for this config:
---https://github.com/folke/lazy.nvim/blob/main/lua/lazy/core/handler/cmd.lua
---@param names string|string[]
---@param loader fun()
---@param opts? rafi.pack.CommandOpts
function M.command(names, loader, opts)
	opts = vim.tbl_extend('keep', opts or {}, { nargs = '*' })
	local stub_opts = vim.deepcopy(opts)
	for _, name in ipairs(type(names) == 'string' and { names } or names) do
		if opts.complete == true then
			local completing = false
			stub_opts.complete = function(_, line)
				-- Still the stub after loader(). Don't recurse into ourselves.
				if completing then
					return {}
				end
				completing = true
				local ok, items = pcall(function()
					loader()
					return vim.fn.getcompletion(line, 'cmdline')
				end)
				completing = false
				return ok and items or {}
			end
		end
		vim.api.nvim_create_user_command(name, function(args)
			pcall(vim.api.nvim_del_user_command, name)
			loader()
			if vim.fn.exists(':' .. name) ~= 2 then
				vim.notify(
					('Loading the plugin did not define :%s'):format(name),
					vim.log.levels.ERROR
				)
				return
			end
			local cmd = { cmd = name, args = args.fargs, mods = args.smods }
			if opts.bang then
				cmd.bang = args.bang
			end
			if args.range > 0 and opts.count then
				cmd.count = args.count
			elseif args.range > 0 and opts.range then
				cmd.range = args.range == 1 and { args.line1 }
					or { args.line1, args.line2 }
			end
			vim.api.nvim_cmd(cmd, {})
		end, stub_opts)
	end
end

---@class rafi.pack.BuildOpts
---@field build fun(path: string) Runs with the plugin (and deps) loaded
---@field is_built? fun(path: string): boolean False runs `build` at startup
---@field deps? string[] Plugins to `:packadd` first, e.g. ones its plugin/ requires

---Register a build step for a plugin. `opts.build(path)` runs when vim.pack
---installs or updates the plugin (PackChanged), after `:packadd` of its deps
---and itself. With `opts.is_built`, the build also runs right away when the
---plugin is installed but `is_built(path)` is false. That covers installs
---vim.pack made before this hook existed: the lockfile sync on the first
---vim.pack call (a fresh `make install`), or an update before the plugin's
---file was sourced.
---@param name string Plugin name, e.g. 'telescope-fzf-native.nvim'
---@param opts rafi.pack.BuildOpts
function M.build(name, opts)
	-- :packadd an installed plugin unless it's already on 'runtimepath', so
	-- its plugin/ files aren't sourced twice.
	local function add(plugin)
		local ok, found = pcall(vim.pack.get, { plugin }, { info = false })
		local rtp = vim.api.nvim_list_runtime_paths()
		if ok and not vim.list_contains(rtp, found[1].path) then
			vim.cmd.packadd(plugin)
		end
	end
	local function run(path)
		for _, dep in ipairs(opts.deps or {}) do
			add(dep)
		end
		add(name)
		opts.build(path)
	end
	vim.api.nvim_create_autocmd('PackChanged', {
		group = vim.api.nvim_create_augroup('rafi.pack.build.' .. name, {}),
		callback = function(ev)
			local data = ev.data
			if data.spec.name == name and data.kind ~= 'delete' then
				run(data.path)
			end
		end,
	})
	if not opts.is_built then
		return
	end
	local ok, plugins = pcall(vim.pack.get, { name }, { info = false })
	local plugin = ok and plugins[1] or nil
	if plugin and not opts.is_built(plugin.path) then
		run(plugin.path)
	end
end

---Add a plugin from a local checkout in dev/<name> if present, otherwise
---install it from `src` with vim.pack.
---@param name string Directory name under dev/
---@param src string Fallback git URL
function M.dev(name, src)
	local dir = vim.fn.stdpath('config') .. '/dev/' .. name
	if not vim.uv.fs_stat(dir) then
		vim.pack.add({ src })
		return
	end
	if vim.list_contains(vim.api.nvim_list_runtime_paths(), dir) then
		return
	end
	vim.opt.rtp:append(dir)
	local doc = dir .. '/doc'
	if vim.uv.fs_stat(doc) and not vim.uv.fs_stat(doc .. '/tags') then
		pcall(vim.cmd.helptags, vim.fn.fnameescape(doc))
	end
	for _, ext in ipairs({ 'vim', 'lua' }) do
		local files = vim.fn.globpath(dir, 'plugin/**/*.' .. ext, false, true)
		table.sort(files)
		for _, file in ipairs(files) do
			vim.cmd.source(vim.fn.fnameescape(file))
		end
	end
end

-- Queries
-- ===

---Whether the plugin is installed via vim.pack (maybe not loaded yet).
---@param name string
---@return boolean
function M.has(name)
	return pcall(vim.pack.get, { name }, { info = false })
end

---Plugins managed by vim.pack, sorted by name. `info = false` skips the
---per-plugin git calls for branches/tags, so listing stays instant.
---@return vim.pack.PlugData[]
function M.list()
	local plugins = vim.pack.get(nil, { info = false })
	table.sort(plugins, function(a, b)
		return a.spec.name:lower() < b.spec.name:lower()
	end)
	return plugins
end

return M
