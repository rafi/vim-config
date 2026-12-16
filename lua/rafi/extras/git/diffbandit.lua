-- Side-by-side diffs that keep each document's shape and line numbers
if vim.fn.executable('git') == 0 then
	return
end

local fugitive = require('rafi.config').enabled('git.fugitive')
local pack = require('rafi.pack')

local load = pack.once(function()
	vim.pack.add({ 'https://github.com/CoreyKaylor/diffbandit.nvim' })
	-- See: https://github.com/CoreyKaylor/diffbandit.nvim#configuration
	require('diffbandit').setup({
		fugitive = {
			-- Open DiffBandit from :Git mergetool, :Git difftool and dd.
			auto_open = fugitive,
		},
	})
end)

-- Set up as neogit's or fugitive's plugin/ file is sourced, so neogit's
-- diffs and fugitive's auto-open hooks get these settings.
pack.on_event(
	'SourcePost~*/neogit/plugin/neogit.lua'
		.. (fugitive and ',*/vim-fugitive/plugin/fugitive.vim' or ''),
	load
)

-- Stubs until the plugin loads, also for the bin/diffbandit launcher
-- (:DiffBanditLaunch).
pack.command({
	'DiffBandit',
	'DiffBanditBuffers',
	'DiffBanditOrig',
	'DiffBanditFolderDiff',
	'DiffBanditGit',
	'DiffBanditGitCurrent',
	'DiffBanditCommitPanel',
	'DiffBanditGitMenu',
	'DiffBanditGitLog',
	'DiffBanditGitCommit',
	'DiffBanditGitCompare',
	'DiffBanditGitCheckout',
	'DiffBanditMerge',
	'DiffBanditLaunch',
}, load, { complete = true, desc = 'DiffBandit' })

-- stylua: ignore start
vim.keymap.set('n', '<leader>gx', '<cmd>DiffBanditGit<CR>', { desc = 'DiffBandit Changes' })
vim.keymap.set('n', '<leader>gX', '<cmd>DiffBanditGitCurrent<CR>', { desc = 'DiffBandit Current File' })
vim.keymap.set('n', '<leader>gk', '<cmd>DiffBanditCommitPanel<CR>', { desc = 'DiffBandit Commit Panel' })
-- stylua: ignore end
