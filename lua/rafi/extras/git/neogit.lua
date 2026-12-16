-- Magit clone for Neovim
if vim.fn.executable('git') == 0 then
	return
end

local pack = require('rafi.pack')

local load = pack.once(function()
	-- Diff viewer integrations, set up by their own files. DiffBandit wins
	-- when enabled, but neogit can't use it for conflict staging, so codediff
	-- or diffview is always added too.
	local config = require('rafi.config')
	local codediff = config.enabled('git.codediff')
	local diffbandit = config.enabled('git.diffbandit')
	if codediff then
		vim.pack.add({ 'https://github.com/esmuellert/codediff.nvim' })
	else
		vim.pack.add({ 'https://github.com/sindrets/diffview.nvim' })
	end
	if diffbandit then
		vim.pack.add({ 'https://github.com/CoreyKaylor/diffbandit.nvim' })
	end
	vim.pack.add({
		'https://github.com/nvim-lua/plenary.nvim',
		'https://github.com/NeogitOrg/neogit',
	})
	-- See: https://github.com/NeogitOrg/neogit#configuration
	require('neogit').setup({
		disable_signs = false,
		disable_context_highlighting = false,
		disable_commit_confirmation = false,
		graph_style = 'unicode',
		diff_viewer = diffbandit and 'diffbandit'
			or codediff and 'codediff'
			or 'diffview',
		integrations = {
			diffview = not codediff,
			codediff = codediff,
			diffbandit = diffbandit,
		},
	})
end)

-- Loads on :Neogit or the keys below.
pack.command('Neogit', load, { desc = 'Open Neogit' })

---@param popup string
---@param action string
---@param args string[]
local function log(popup, action, args)
	load()
	require('neogit').action(popup, action, args)()
end

vim.keymap.set('n', '<leader>mg', '<cmd>Neogit<CR>', { desc = 'Neogit' })

vim.keymap.set('n', '<leader>gl', function()
	log('log', 'log_all_branches', {
		'--max-count=256',
		'--graph',
		'--decorate',
		'--topo-order',
		'--color',
	})
end, { desc = 'Log all branches' })

vim.keymap.set('x', '<leader>gL', function()
	local file = vim.fn.expand('%')
	vim.cmd([[execute 'normal! \<ESC>']])
	local line_start = vim.fn.getpos("'<")[2]
	local line_end = vim.fn.getpos("'>")[2]
	log(
		'log',
		'log_current',
		{ '-L' .. line_start .. ',' .. line_end .. ':' .. file }
	)
end, { desc = 'Neogit Log for this range' })

vim.keymap.set('n', '<leader>gL', function()
	log('log', 'log_current', { '--', vim.fn.expand('%') })
end, { desc = 'Neogit Log for this file' })
