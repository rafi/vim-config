-- Snacks picker keys and vim.ui.select (snacks.nvim)
-- Core (plugin/snacks.lua) keeps the picker settings, so snacks pickers
-- other files open look the same, but maps no picker keys. Disable this
-- extra to use another picker, like editor.telescope or editor.fzf.
-- Derived from LazyVim (Apache-2.0), modified for this config:
-- https://github.com/LazyVim/LazyVim/blob/main/lua/lazyvim/plugins/extras/editor/snacks_picker.lua
-- https://github.com/LazyVim/LazyVim/blob/main/lua/lazyvim/plugins/util.lua
local pick = require('rafi.util.pick')

-- Snacks hooks vim.ui.select on UIEnter, after extras are sourced. editor.fzf
-- turns `ui_select` off, so fzf-lua keeps it.
Snacks.config.picker.enabled = true

local function zoxide()
	Snacks.picker.zoxide({
		confirm = function(picker)
			picker:close()
			local item = picker:current()
			if item and item.file then
				vim.cmd.tcd(item.file)
			end
		end,
	})
end

-- Lists vim.pack plugins with a preview of each spec; selecting one runs
-- :tcd into the plugin directory. Inactive plugins (installed but not added
-- this session) are dimmed.
local function plugins()
	local items = {} ---@type snacks.picker.finder.Item[]
	for _, plugin in ipairs(require('rafi.pack').list()) do
		items[#items + 1] = {
			text = plugin.spec.name,
			file = plugin.path,
			dir = true,
			active = plugin.active,
			preview = { text = vim.inspect(plugin), ft = 'lua' },
		}
	end
	Snacks.picker.pick({
		title = 'Plugins',
		items = items,
		preview = 'preview',
		format = function(item)
			local hl = item.active and 'SnacksPickerFile' or 'SnacksPickerComment'
			return { { item.text, hl } }
		end,
		confirm = function(picker, item)
			picker:close()
			if item then
				vim.cmd.tcd(vim.fn.fnameescape(item.file))
				vim.notify('Tab directory: ' .. item.file)
			end
		end,
	})
end

-- Maps a key unless something already did. An extra that maps the same key
-- (editor.telescope, editor.fzf, util.octo...) wins either way: sourced
-- earlier, its key is kept, sourced later, it replaces this one.
local function map(mode, lhs, rhs, desc, opts)
	opts = vim.tbl_extend('force', { desc = desc }, opts or {})
	for _, m in ipairs(type(mode) == 'table' and mode or { mode }) do
		if vim.fn.maparg(lhs, m) == '' then
			vim.keymap.set(m, lhs, rhs, opts)
		end
	end
end

local remap = { remap = true }

-- stylua: ignore start

-- Picker
map({ 'n', 'x' }, '<leader><localleader>', function() Snacks.picker() end, 'Pickers')
map('n', '<localleader>r', '<leader>sR', 'Resume Last', remap)
map({ 'n', 'x' }, '<localleader>u', function() Snacks.picker.spelling() end, 'Spellcheck')
map({ 'n', 'x' }, '<localleader>z', zoxide, 'Zoxide')
map('n', '<leader>,', function() Snacks.picker.buffers() end, 'Buffers')
map('n', '<leader>/', pick('grep'), 'Grep (Root Dir)')
map('n', '<leader>:', function() Snacks.picker.command_history() end, 'Command History')
-- NOTE: Conflict: rafi.config.keymaps' <leader><leader> (Visual Mode) wins.
-- map('n', '<leader><space>', pick('files'), 'Find Files (Root Dir)')

-- Find
map('n', '<leader>fb', function() Snacks.picker.buffers() end, 'Buffers')
map('n', '<leader>fB', function() Snacks.picker.buffers({ hidden = true, nofile = true }) end, 'Buffers (all)')
map('n', '<leader>fc', pick.config_files(), 'Find Config File')
map('n', '<leader>ff', pick('files'), 'Find Files (Root Dir)')
map('n', '<leader>fF', pick('files', { root = false }), 'Find Files (cwd)')
map('n', '<leader>fg', function() Snacks.picker.git_files() end, 'Find Files (git-files)')
map('n', '<leader>fr', pick('oldfiles'), 'Recent')
map('n', '<leader>fR', function() Snacks.picker.recent({ filter = { cwd = true } }) end, 'Recent (cwd)')
map('n', '<leader>fp', function() Snacks.picker.projects() end, 'Projects')

-- Git
-- NOTE: Conflict: git.gitsigns, git.fugitive and git.blame win <leader>gb
-- when enabled. <leader>gm opens the same picker.
map('n', '<leader>gb', function() Snacks.picker.git_log_line() end, 'Git Blame Line')
map('n', '<leader>gd', function() Snacks.picker.git_diff() end, 'Git Diff (hunks)')
-- NOTE: Conflict: diffview's <leader>gD (git.diffview extra) wins.
-- map('n', '<leader>gD', function() Snacks.picker.git_diff({ base = 'origin', group = true }) end, 'Git Diff (origin)')
map('n', '<leader>gf', function() Snacks.picker.git_log_file() end, 'Git Current File History')
map('n', '<leader>gF', function() Snacks.picker.files({ pattern = vim.fn.expand('<cword>') }) end, 'Find File')
map('n', '<leader>gi', function() Snacks.picker.gh_issue() end, 'GitHub Issues (open)')
map('n', '<leader>gI', function() Snacks.picker.gh_issue({ state = 'all' }) end, 'GitHub Issues (all)')
-- NOTE: Conflict: git.fugitive and git.neogit win <leader>gl, and
-- git.neogit wins <leader>gL, when enabled.
map('n', '<leader>gl', function() Snacks.picker.git_log({ cwd = require('rafi.util.root').git() }) end, 'Git Log')
map('n', '<leader>gL', function() Snacks.picker.git_log() end, 'Git Log (cwd)')
map('n', '<leader>gm', function() Snacks.picker.git_log_line() end, 'Git Blame Line')
map('n', '<leader>gp', function() Snacks.picker.gh_pr() end, 'GitHub Pull Requests (open)')
map('n', '<leader>gP', function() Snacks.picker.gh_pr({ state = 'all' }) end, 'GitHub Pull Requests (all)')
map('n', '<leader>gs', function() Snacks.picker.git_status() end, 'Git Status')
map('n', '<leader>gS', function() Snacks.picker.git_stash() end, 'Git Stash')

-- Grep
map('n', '<leader>sb', function() Snacks.picker.lines() end, 'Buffer Lines')
map('n', '<leader>sB', function() Snacks.picker.grep_buffers() end, 'Grep Open Buffers')
map('n', '<leader>sg', pick('live_grep'), 'Grep (Root Dir)')
map('n', '<leader>sG', pick('live_grep', { root = false }), 'Grep (cwd)')
map('n', '<leader>sp', plugins, 'Plugins')
map({ 'n', 'x' }, '<leader>sw', pick('grep_word'), 'Visual selection or word (Root Dir)')
map({ 'n', 'x' }, '<leader>sW', pick('grep_word', { root = false }), 'Visual selection or word (cwd)')

-- Search
map('n', '<leader>s"', function() Snacks.picker.registers() end, 'Registers')
map('n', '<leader>s/', function() Snacks.picker.search_history() end, 'Search History')
map('n', '<leader>sa', function() Snacks.picker.autocmds() end, 'Autocmds')
map('n', '<leader>sc', function() Snacks.picker.command_history() end, 'Command History')
map('n', '<leader>sC', function() Snacks.picker.commands() end, 'Commands')
map('n', '<leader>sd', function() Snacks.picker.diagnostics() end, 'Diagnostics')
map('n', '<leader>sD', function() Snacks.picker.diagnostics_buffer() end, 'Buffer Diagnostics')
map('n', '<leader>sh', function() Snacks.picker.help() end, 'Help Pages')
map('n', '<leader>sH', function() Snacks.picker.highlights() end, 'Highlights')
map('n', '<leader>si', function() Snacks.picker.icons() end, 'Icons')
map('n', '<leader>sj', function() Snacks.picker.jumps() end, 'Jumps')
map('n', '<leader>sk', function() Snacks.picker.keymaps() end, 'Keymaps')
map('n', '<leader>sl', function() Snacks.picker.loclist() end, 'Location List')
map('n', '<leader>sM', function() Snacks.picker.man() end, 'Man Pages')
map('n', '<leader>sm', function() Snacks.picker.marks() end, 'Marks')
map('n', '<leader>sR', function() Snacks.picker.resume({ exclude = { 'explorer' } }) end, 'Resume')
map('n', '<leader>sq', function() Snacks.picker.qflist() end, 'Quickfix List')
map('n', '<leader>su', function() Snacks.picker.undo() end, 'Undotree')

-- LSP
map('n', '<leader>cil', function() Snacks.picker.lsp_config() end, 'LSP Info')

-- UI
map('n', '<leader>uC', function() Snacks.picker.colorschemes() end, 'Colorschemes')

-- stylua: ignore end
