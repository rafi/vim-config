-- Markdown zettelkasten or wiki with telescope (telekasten.nvim)
local pack = require('rafi.pack')

local load = pack.once(function()
	vim.pack.add({
		'https://github.com/nvim-lua/plenary.nvim',
		'https://github.com/nvim-telescope/telescope.nvim',
		'https://github.com/nvim-telekasten/telekasten.nvim',
	})
	require('telekasten').setup({
		home = vim.fn.expand('~/notebook'),
	})
end)

-- Stub until setup() defines the real command.
pack.command('Telekasten', load)

-- NOTE: Conflict: org.obsidian, org.vimwiki and org.zk also map `<leader>z*`
-- keys.
-- stylua: ignore start
vim.keymap.set('n', '<leader>zn', function() load() require('telekasten').new_note() end, { desc = 'New note' })
vim.keymap.set('n', '<leader>zN', function() load() require('telekasten').new_templated_note() end, { desc = 'New templated note' })
vim.keymap.set('n', '<leader>zf', function() load() require('telekasten').find_notes() end, { desc = 'Find notes' })
vim.keymap.set('n', '<leader>zg', function() load() require('telekasten').search_notes() end, { desc = 'Search notes' })
vim.keymap.set('n', '<leader>zo', function() load() require('telekasten').panel() end, { desc = 'Telekasten panel' })
vim.keymap.set('n', '<leader>zt', function() load() require('telekasten').show_tags() end, { desc = 'Show tags' })
vim.keymap.set('n', '<leader>zd', function() load() require('telekasten').find_daily_notes() end, { desc = 'Daily notes' })
vim.keymap.set('n', '<leader>zb', function() load() require('telekasten').show_backlinks() end, { desc = 'Backlinks' })
vim.keymap.set('n', '<leader>zl', function() load() require('telekasten').find_friends() end, { desc = 'Find friends' })
vim.keymap.set('n', '<leader>zm', function() load() require('telekasten').browse_media() end, { desc = 'Browse media' })
-- stylua: ignore end
