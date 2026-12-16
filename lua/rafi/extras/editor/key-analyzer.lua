-- Visualize keyboard mappings for a prefix on a keyboard layout
local pack = require('rafi.pack')

local load = pack.once(function()
	vim.pack.add({ 'https://github.com/meznaric/key-analyzer.nvim' })
	-- Setup creates the :KeyAnalyzer command, replacing the stub below.
	require('key-analyzer').setup({})
end)

pack.command('KeyAnalyzer', load, {
	nargs = '+',
	desc = 'Analyze keyboard mappings for a specific prefix and mode',
	complete = true,
})
