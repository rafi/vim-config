-- File explorer sidebar (snacks.nvim), also opens directories
-- Turns on the explorer in the core snacks setup (plugin/snacks.lua), which
-- leaves it off. Disable this extra to use another explorer.
-- Derived from LazyVim (Apache-2.0), modified for this config:
-- https://github.com/LazyVim/LazyVim/blob/main/lua/lazyvim/plugins/extras/editor/snacks_explorer.lua
-- https://github.com/LazyVim/LazyVim/blob/main/lua/lazyvim/plugins/extras/editor/snacks_picker.lua

-- editor.neo-tree replaces this explorer, so both don't open directories
-- or map the same keys.
if require('rafi.config').enabled('editor.neo-tree') then
	return
end

local pick = require('rafi.util.pick')
local root = require('rafi.util.root')

-- Snacks loads the explorer on the first BufEnter, after extras are
-- sourced, so enabling it here still hooks directory buffers (netrw).
Snacks.config.explorer = Snacks.config.merge(Snacks.config.explorer or {}, {
	enabled = true,
	replace_netrw = true,
})

-- File and top line under the cursor of each closed explorer, keyed by its
-- directory. Kept for this Neovim run only.
---@type table<string, {file: string, top: number}>
local sessions = {}

-- Directory of an explorer item, or of its parent when it's a file or a
-- closed directory.
---@param item snacks.picker.Item
local function item_dir(item)
	if not item.dir or not item.open then
		item = item.parent
	end
	return item.file
end

Snacks.config.picker = Snacks.config.merge(Snacks.config.picker or {}, {
	layouts = {
		-- Dim behind pickers, but keep the explorer (zindex 30) visible.
		default = { layout = { backdrop = { win = { zindex = 29 } } } },
	},
	sources = {
		explorer = {
			hidden = true,
			ignored = true,
			-- Disables auto-focusing/scoping to the current active file
			follow_file = false,
			layout = {
				cycle = false,
				auto_hide = { 'input' },
			},
			jump = { close = true },
			-- Remember the cursor for this directory (see open() below).
			on_close = function(picker)
				local item = picker:current()
				if item and item.file then
					sessions[picker:cwd()] = { file = item.file, top = picker.list.top }
				end
			end,
			actions = {
				-- Find in path.
				find_in_path = function(_, item)
					pick('files', { cwd = item_dir(item) })()
				end,
				-- Grep in path.
				grep_in_path = function(_, item)
					pick('live_grep', { cwd = item_dir(item) })()
				end,
				-- Search and replace in path.
				search_replace_in_path = function(_, item)
					require('grug-far').open({
						prefills = { paths = vim.fn.fnameescape(item_dir(item)) },
					})
				end,
				-- Cycle explorer width: normal → large → small.
				toggle_width = function()
					local normal = 30
					local large = normal * 1.9
					local small = math.floor(normal / 1.6)
					local cur_width = vim.fn.winwidth(0)
					local new_width = normal
					if cur_width > normal then
						new_width = small
					elseif cur_width == normal then
						new_width = large
					end
					vim.cmd(new_width .. ' wincmd |')
				end,
			},
			win = {
				list = {
					keys = {
						['K'] = 'toggle_preview',
						['<esc>'] = false,
						['<c-h>'] = false,
						['<c-l>'] = false,
						['sv'] = 'edit_split',
						['sg'] = 'edit_vsplit',
						['st'] = 'edit_tab',
						['gf'] = 'find_in_path',
						['gr'] = 'grep_in_path',
						['gz'] = 'search_replace_in_path',
						['w'] = 'toggle_width',
					},
				},
			},
		},
	},
})

-- Close a focused explorer. Otherwise run `cb`, which opens an explorer or
-- reveals the current file in the open one, then focus the explorer.
---@param cb fun()
local function explorer(cb)
	return function()
		local picker = Snacks.picker.get({ source = 'explorer' })[1]
		if picker and picker:is_focused() then
			picker:close()
			return
		end
		cb()
		picker = Snacks.picker.get({ source = 'explorer' })[1]
		if picker then
			picker:focus()
		end
	end
end

-- Open the explorer. The cursor goes back to the file it was on when an
-- explorer for the same directory was last closed, with the same scroll.
-- Matches by path, so it still works after folders open or close.
---@param opts? snacks.picker.explorer.Config|{}
local function open(opts)
	opts = opts or {}
	local session = sessions[vim.fs.normalize(opts.cwd or vim.uv.cwd())]
	if session and vim.uv.fs_stat(session.file) then
		opts.on_show = function(picker)
			-- Expand the parent folders in case they were closed since.
			require('snacks.explorer.tree'):open(session.file)
			picker:find({
				on_done = function()
					if picker.closed then
						return
					end
					for item, idx in picker:iter() do
						if item.file == session.file then
							picker.list:view(idx, session.top)
							return
						end
					end
				end,
			})
		end
	end
	return Snacks.explorer(opts)
end

-- Reveal the current file in the explorer. When none is open, open one at
-- `cwd` first. Snacks.explorer.reveal() ignores `cwd` and opens at the
-- current directory.
---@param cwd string
local function reveal(cwd)
	local file = vim.api.nvim_buf_get_name(0)
	if Snacks.picker.get({ source = 'explorer' })[1] then
		Snacks.explorer.reveal({ file = file })
		return
	end
	Snacks.explorer({
		cwd = cwd,
		on_show = function()
			Snacks.explorer.reveal({ file = file })
		end,
	})
end

local function map(lhs, rhs, desc, opts)
	opts = vim.tbl_extend('force', { desc = desc }, opts or {})
	vim.keymap.set('n', lhs, rhs, opts)
end

local remap = { remap = true }

-- stylua: ignore start
map('<leader>fe', function() open({ cwd = root() }) end, 'Explorer Snacks (root dir)')
map('<leader>fE', function() open() end, 'Explorer Snacks (cwd)')
map('<leader>e', '<leader>fe', 'Explorer Snacks (root dir)', remap)
map('<leader>E', '<leader>fE', 'Explorer Snacks (cwd)', remap)
map('<localleader>e', '<leader>fe', 'Explorer Tree', remap)
map('<localleader>E', '<leader>fE', 'Explorer Tree (cwd)', remap)
map('<localleader>a', explorer(function() reveal(root()) end), 'Reveal in Explorer')
map('<localleader>A', explorer(function() reveal(vim.uv.cwd()) end), 'Reveal in Explorer (cwd)')
-- stylua: ignore end
