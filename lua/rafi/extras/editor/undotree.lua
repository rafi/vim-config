-- Visualize the undo history tree
local pack = require('rafi.pack')

-- Its plugin/ defines the commands, replacing these stubs.
pack.command({
	'UndotreeToggle',
	'UndotreeShow',
	'UndotreeHide',
	'UndotreeFocus',
	'UndotreePersistUndo',
}, function()
	vim.pack.add({ 'https://github.com/mbbill/undotree' })
end, { desc = 'Undo Tree' })

vim.keymap.set(
	'n',
	'<leader>gu',
	'<cmd>UndotreeToggle<CR>',
	{ desc = 'Undo Tree' }
)
