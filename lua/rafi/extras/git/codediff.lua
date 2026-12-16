-- Live code review with VSCode style diffs
if vim.fn.executable('git') == 0 then
	return
end

local pack = require('rafi.pack')

local load = pack.once(function()
	-- No build hook: the diff library downloads on first use and after updates.
	vim.pack.add({ 'https://github.com/esmuellert/codediff.nvim' })
	-- See: https://github.com/esmuellert/codediff.nvim#configuration
	require('codediff').setup({
		keymaps = {
			view = {
				-- Same keys as git.diffview and gitsigns hunk maps.
				toggle_explorer = '<localleader>e',
				focus_explorer = '<localleader>a',
				stage_hunk = '<leader>ghs',
				unstage_hunk = '<leader>ghu',
				discard_hunk = '<leader>ghr',
			},
		},
	})
end)

-- Set up as neogit's plugin/ file is sourced, so neogit's diffs get these
-- settings.
pack.on_event('SourcePost~*/neogit/plugin/neogit.lua', load)

pack.command(
	'CodeDiff',
	load,
	{ bang = true, range = true, complete = true, desc = 'CodeDiff' }
)

-- stylua: ignore start
vim.keymap.set('n', '<leader>gC', '<cmd>CodeDiff<CR>', { desc = 'CodeDiff Review Changes' })
vim.keymap.set('n', '<leader>gH', '<cmd>CodeDiff history %<CR>', { desc = 'CodeDiff File History' })
vim.keymap.set('x', '<leader>gH', ':CodeDiff history<CR>', { desc = 'CodeDiff Range History', silent = true })
-- stylua: ignore end
