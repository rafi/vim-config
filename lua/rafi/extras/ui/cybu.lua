-- Cycle buffers with a notification window listing them (cybu.nvim)
local pack = require('rafi.pack')

local load = pack.once(function()
	vim.pack.add({
		'https://github.com/nvim-lua/plenary.nvim',
		'https://github.com/ghillb/cybu.nvim',
	})
	require('cybu').setup({})
end)

-- NOTE: Conflict: ui.cybu wins over core `[b`/`]b` (bufferline,
-- rafi.config.keymaps) and `<C-Tab>`/`<C-S-Tab>` (tabs) when enabled.
local function set_keys()
	-- stylua: ignore start
	vim.keymap.set('n', '[b', function() load() require('cybu').cycle('prev') end, { desc = 'Prev Buffer' })
	vim.keymap.set('n', ']b', function() load() require('cybu').cycle('next') end, { desc = 'Next Buffer' })
	vim.keymap.set('n', '<C-S-Tab>', function() load() require('cybu').cycle('prev', 'last_used') end, { desc = 'Prev Last-used Buffer' })
	vim.keymap.set('n', '<C-Tab>', function() load() require('cybu').cycle('next', 'last_used') end, { desc = 'Next Last-used Buffer' })
	-- stylua: ignore end
end

set_keys()
-- rafi.config.keymaps loads on `later` and maps the same keys.
pack.on_keymaps(set_keys)
