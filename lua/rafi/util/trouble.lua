local M = {}

local loaded = false
function M.load()
	if loaded then
		return
	end

	vim.pack.add({ 'https://github.com/folke/trouble.nvim' })
	-- Setup creates the :Trouble command, replacing the extra's stub.
	require('trouble').setup({
		modes = {
			lsp = {
				win = { position = 'right' },
			},
		},
	})
	loaded = true
end

return M
