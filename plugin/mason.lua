-- Portable package manager for Neovim
if require('rafi.config').disabled('mason') then
	return
end

-- Derived from LazyVim (Apache-2.0), modified for this config:
-- https://github.com/LazyVim/LazyVim/blob/main/lua/lazyvim/plugins/lsp/init.lua

local pack = require('rafi.pack')

-- Tools installed by mason, besides LSP servers from mason-lspconfig and the
-- `tools` extras and lua/plugins/ files register with rafi.util.lang.
local ensure_installed = {
	'stylua',
	'shfmt',
}

pack.later(function()
	require('rafi.util.lsp').mason()
	local mr = require('mason-registry')
	local tools = vim.list_extend(
		vim.deepcopy(ensure_installed),
		require('rafi.util.lang').tools
	)
	mr.refresh(function()
		for _, tool in ipairs(tools) do
			if not mr.has_package(tool) then
				vim.notify(
					('mason has no package %q, skipping it'):format(tool),
					vim.log.levels.WARN
				)
			else
				local p = mr.get_package(tool)
				if not p:is_installed() and not p:is_installing() then
					p:install()
				end
			end
		end
	end)
end)

-- Stub until setup runs, e.g. `nvim +Mason`.
pack.command('Mason', function()
	require('rafi.util.lsp').mason()
end, { desc = 'Mason' })

vim.keymap.set('n', '<leader>cm', '<cmd>Mason<CR>', { desc = 'Mason' })
