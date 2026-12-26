---@type vim.lsp.Config
return {
	-- luau-lsp loads definition files only from command-line flags, so pass on
	-- the ones listed in settings.
	cmd = function(dispatchers, config)
		local cmd = { 'luau-lsp', 'lsp' }
		local root = config.root_dir or vim.uv.cwd()
		local files = vim.tbl_get(config, 'settings', 'luau-lsp', 'types', 'definitionFiles')
		for name, file in pairs(files or {}) do
			local path = vim.fs.joinpath(root, file)
			if vim.uv.fs_stat(path) then
				table.insert(cmd, ('--definitions=%s=%s'):format(name, path))
			end
		end
		return vim.lsp.rpc.start(cmd, dispatchers, { cwd = root })
	end,
	root_markers = { 'tern.d.luau', '.git' },
	settings = {
		['luau-lsp'] = {
			platform = { type = 'standard' },
			sourcemap = { enabled = false },
			types = { definitionFiles = { ['@tern'] = 'tern.d.luau' } },
		},
	},
}
