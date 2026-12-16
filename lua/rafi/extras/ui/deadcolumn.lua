-- Show colorcolumn dynamically
local pack = require('rafi.pack')

-- Load after the first screen, it only redraws on cursor and window events.
pack.on_event('BufReadPre,BufNewFile', function()
	pack.later(function()
		-- Its plugin/ calls setup() with defaults, so call it again with opts.
		vim.pack.add({ 'https://github.com/Bekaboo/deadcolumn.nvim' })
		require('deadcolumn').setup({ scope = 'visible' })
	end)
end)
