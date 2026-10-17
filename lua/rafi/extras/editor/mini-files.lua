-- Column-based file explorer (mini.files)
-- Derived from LazyVim (Apache-2.0), modified for this config:
-- https://github.com/LazyVim/LazyVim/blob/main/lua/lazyvim/plugins/extras/editor/mini-files.lua
local opts = {
	windows = {
		preview = true,
		width_focus = 30,
		width_preview = 30,
	},
	options = {
		-- Off, so the snacks explorer or neo-tree still opens directories.
		use_as_default_explorer = false,
	},
}

-- Explorer buffer keys: toggle dotfiles and preview, set cwd, open in a
-- split or tab, and find, grep or replace in the entry's directory. They
-- match the snacks explorer keys (editor.snacks-explorer).
local function setup_buffer_maps()
	local show_dotfiles = true
	local filter_show = function()
		return true
	end
	local filter_hide = function(fs_entry)
		return not vim.startswith(fs_entry.name, '.')
	end

	local toggle_dotfiles = function()
		show_dotfiles = not show_dotfiles
		local new_filter = show_dotfiles and filter_show or filter_hide
		require('mini.files').refresh({ content = { filter = new_filter } })
	end

	local show_preview = opts.windows.preview
	local toggle_preview = function()
		show_preview = not show_preview
		local files = require('mini.files')
		files.refresh({ windows = { preview = show_preview } })
		-- refresh() keeps a preview that is already shown.
		if not show_preview then
			files.trim_right()
		end
	end

	-- Opens the entry in a window `split_cmd` creates. With `close_on_file`,
	-- closes the explorer when the entry is a file.
	---@param buf_id integer
	---@param lhs string
	---@param split_cmd string
	---@param desc string
	---@param close_on_file boolean
	local map_split = function(buf_id, lhs, split_cmd, desc, close_on_file)
		local rhs = function()
			local new_target_window
			local cur_target_window =
				require('mini.files').get_explorer_state().target_window
			if cur_target_window ~= nil then
				vim.api.nvim_win_call(cur_target_window, function()
					vim.cmd(split_cmd)
					new_target_window = vim.api.nvim_get_current_win()
				end)

				require('mini.files').set_target_window(new_target_window)
				require('mini.files').go_in({ close_on_file = close_on_file })
			end
		end

		if close_on_file then
			desc = desc .. ' and close'
		end
		vim.keymap.set('n', lhs, rhs, { buffer = buf_id, desc = desc })
	end

	-- Directory of the entry under the cursor, or its parent for a file.
	---@return string?
	local entry_dir = function()
		local entry = require('mini.files').get_fs_entry()
		if not entry then
			return
		end
		return entry.fs_type == 'directory' and entry.path
			or vim.fs.dirname(entry.path)
	end

	-- Closes the explorer, then runs `fn` with the entry's directory.
	---@param fn fun(dir: string)
	local in_path = function(fn)
		return function()
			local dir = entry_dir()
			if dir and require('mini.files').close() ~= false then
				fn(dir)
			end
		end
	end

	local pick = require('rafi.util.pick')
	local find_in_path = in_path(function(dir)
		pick.open('files', { cwd = dir })
	end)
	local grep_in_path = in_path(function(dir)
		pick.open('live_grep', { cwd = dir })
	end)
	local search_replace_in_path = in_path(function(dir)
		local ok, grug_far = pcall(require, 'grug-far')
		if not ok then
			vim.notify('grug-far.nvim is not loaded (editor.grug-far)')
			return
		end
		grug_far.open({ prefills = { paths = vim.fn.fnameescape(dir) } })
	end)

	local files_set_cwd = function()
		local cur_entry_path = require('mini.files').get_fs_entry().path
		local cur_directory = vim.fs.dirname(cur_entry_path)
		if cur_directory ~= nil then
			vim.fn.chdir(cur_directory)
		end
	end

	local group = vim.api.nvim_create_augroup('rafi.mini-files', {})
	vim.api.nvim_create_autocmd('User', {
		group = group,
		pattern = 'MiniFilesBufferCreate',
		callback = function(args)
			local buf_id = args.data.buf_id
			local function bmap(lhs, rhs, desc)
				vim.keymap.set('n', lhs, rhs, { buffer = buf_id, desc = desc })
			end

			local m = opts.mappings or {}
			bmap(m.toggle_hidden or 'g.', toggle_dotfiles, 'Toggle hidden files')
			bmap(m.change_cwd or 'gc', files_set_cwd, 'Set cwd')
			bmap('K', toggle_preview, 'Toggle preview')
			bmap('gf', find_in_path, 'Find in path')
			bmap('gr', grep_in_path, 'Grep in path')
			bmap('gz', search_replace_in_path, 'Search and replace in path')

			-- stylua: ignore start
			local h, v = 'belowright split', 'belowright vertical split'
			map_split(buf_id, m.go_in_horizontal or '<C-w>s', h, 'Open in horizontal split', false)
			map_split(buf_id, m.go_in_vertical or '<C-w>v', v, 'Open in vertical split', false)
			map_split(buf_id, m.go_in_horizontal_plus or '<C-w>S', h, 'Open in horizontal split', true)
			map_split(buf_id, m.go_in_vertical_plus or '<C-w>V', v, 'Open in vertical split', true)
			-- stylua: ignore end

			-- Same keys as the snacks picker and explorer.
			map_split(buf_id, 'sv', h, 'Open in horizontal split', true)
			map_split(buf_id, 'sg', v, 'Open in vertical split', true)
			map_split(buf_id, 'st', 'tab split', 'Open in tab', true)
		end,
	})

	vim.api.nvim_create_autocmd('User', {
		group = group,
		pattern = 'MiniFilesActionRename',
		callback = function(event)
			Snacks.rename.on_rename_file(event.data.from, event.data.to)
		end,
	})
end

local loaded = false
local function load()
	if loaded then
		return
	end
	loaded = true
	vim.pack.add({ 'https://github.com/nvim-mini/mini.files' })
	require('mini.files').setup(opts)
	setup_buffer_maps()
end

vim.keymap.set('n', '<leader>fm', function()
	load()
	require('mini.files').open(vim.api.nvim_buf_get_name(0), true)
end, { desc = 'Open mini.files (Directory of Current File)' })

vim.keymap.set('n', '<leader>fM', function()
	load()
	require('mini.files').open(vim.uv.cwd(), true)
end, { desc = 'Open mini.files (cwd)' })
