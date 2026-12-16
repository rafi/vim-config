-- Tabpage interface for cycling through diffs
if vim.fn.executable('git') == 0 then
	return
end

local pack = require('rafi.pack')

local load = pack.once(function()
	vim.pack.add({ 'https://github.com/sindrets/diffview.nvim' })
	local actions = require('diffview.actions')
	require('diffview').setup({
		enhanced_diff_hl = true, -- See ':h diffview-config-enhanced_diff_hl'
		keymaps = {
			view = {
				{ 'n', 'q', actions.close },
				{ 'n', '<Tab>', actions.select_next_entry },
				{ 'n', '<S-Tab>', actions.select_prev_entry },
				{ 'n', '<localleader>a', actions.focus_files },
				{ 'n', '<localleader>e', actions.toggle_files },
			},
			file_panel = {
				{ 'n', 'q', actions.close },
				{ 'n', 'h', actions.prev_entry },
				{ 'n', 'o', actions.focus_entry },
				{ 'n', 'gf', actions.goto_file },
				{ 'n', 'sg', actions.goto_file_split },
				{ 'n', 'st', actions.goto_file_tab },
				{ 'n', '<C-r>', actions.refresh_files },
				{ 'n', '<localleader>e', actions.toggle_files },
			},
			file_history_panel = {
				{ 'n', 'q', '<cmd>DiffviewClose<CR>' },
				{ 'n', 'o', actions.focus_entry },
				{ 'n', 'O', actions.options },
			},
		},
	})
end)

-- neogit adds diffview unless git.codediff is enabled. Set it up as neogit's
-- plugin/ file is sourced, so neogit's diffs get these settings.
if not require('rafi.config').enabled('git.codediff') then
	pack.on_event('SourcePost~*/neogit/plugin/neogit.lua', load)
end

pack.command({
	'DiffviewOpen',
	'DiffviewClose',
	'DiffviewFileHistory',
	'DiffviewFocusFiles',
	'DiffviewToggleFiles',
	'DiffviewRefresh',
	'DiffviewLog',
}, load, { desc = 'Diffview' })

vim.api.nvim_create_autocmd({ 'WinEnter', 'BufEnter' }, {
	group = vim.api.nvim_create_augroup('rafi.diffview', {}),
	pattern = 'diffview:///panels/*',
	callback = function()
		vim.opt_local.cursorline = true
		vim.opt_local.winhighlight = 'CursorLine:WildMenu'
	end,
})

-- stylua: ignore start
vim.keymap.set('n', '<leader>gD', '<cmd>DiffviewFileHistory %<CR>', { desc = 'Diff File' })
vim.keymap.set('n', '<leader>gv', '<cmd>DiffviewOpen<CR>', { desc = 'Diff View' })
-- stylua: ignore end
