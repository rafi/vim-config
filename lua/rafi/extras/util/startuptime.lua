-- Measure startup time (vim-startuptime)
local pack = require('rafi.pack')

local load = pack.once(function()
	vim.g.startuptime_tries = 10
	vim.pack.add({ 'https://github.com/dstein64/vim-startuptime' })
end)

-- The stub only loads the plugin, which defines :StartupTime.
pack.command('StartupTime', load, {
	nargs = '*',
	range = true,
	bang = true,
})
