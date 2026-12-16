-- rafi.pack: command stubs (pack.command), build steps (pack.build) and
-- local checkouts (pack.dev). Runs in-process with fake commands and
-- loaders; pack.build uses mini.misc, which rafi.pack itself adds, as an
-- installed plugin.

local H = require('helpers')

local pack = require('rafi.pack')

-- Collects vim.notify messages, so errors can be asserted.
local notified ---@type string[]
local notify = vim.notify

-- Commands and augroups created by a case, removed after it.
local commands = {
	'RafiTestBroken',
	'RafiTestFwd',
	'RafiTestCount',
	'RafiTestComp',
	'RafiTestCompBroken',
}

local T = MiniTest.new_set({
	hooks = {
		pre_case = function()
			notified = {}
			vim.notify = function(msg)
				table.insert(notified, msg)
			end
			vim.api.nvim_buf_set_lines(0, 0, -1, false, { 'a', 'b', 'c', 'd' })
		end,
		post_case = function()
			vim.notify = notify
			for _, name in ipairs(commands) do
				pcall(vim.api.nvim_del_user_command, name)
			end
			pcall(vim.api.nvim_del_augroup_by_name, 'rafi.pack.build.mini.misc')
		end,
	},
})

T['command()'] = MiniTest.new_set()

T['command()']['errors once when load() defines nothing'] = function()
	local calls = 0
	pack.command('RafiTestBroken', function()
		calls = calls + 1
	end)
	vim.cmd('RafiTestBroken x')
	H.eq(calls, 1)
	H.eq(#notified, 1)
	H.expect.no_equality(notified[1]:find(':RafiTestBroken', 1, true), nil)
end

T['command()']['re-runs with mods, range, bang and args'] = function()
	local got ---@type table
	pack.command('RafiTestFwd', function()
		vim.api.nvim_create_user_command('RafiTestFwd', function(a)
			got = {
				args = a.args,
				nfargs = #a.fargs,
				bang = a.bang,
				line1 = a.line1,
				line2 = a.line2,
				vertical = a.smods.vertical,
			}
		end, { nargs = '*', bang = true, range = true })
	end, { bang = true, range = true })
	vim.cmd([[vertical 2,3RafiTestFwd! { title = "a b" }]])
	H.eq(got, {
		args = '{ title = "a b" }',
		nfargs = 6,
		bang = true,
		line1 = 2,
		line2 = 3,
		vertical = true,
	})
end

T['command()']['re-runs with a count'] = function()
	local count ---@type integer
	pack.command('RafiTestCount', function()
		vim.api.nvim_create_user_command('RafiTestCount', function(a)
			count = a.count
		end, { count = true })
	end, { count = true })
	vim.cmd('3RafiTestCount')
	H.eq(count, 3)
end

T['command()']['completes lazily with the real command'] = function()
	pack.command('RafiTestComp', function()
		vim.api.nvim_create_user_command('RafiTestComp', function() end, {
			nargs = 1,
			complete = function()
				return { 'alpha', 'beta' }
			end,
		})
	end, { complete = true })
	H.eq(vim.fn.getcompletion('RafiTestComp ', 'cmdline'), { 'alpha', 'beta' })
end

T['command()']['broken lazy completion does not recurse'] = function()
	pack.command('RafiTestCompBroken', function() end, { complete = true })
	H.eq(vim.fn.getcompletion('RafiTestCompBroken ', 'cmdline'), {})
end

T['build()'] = MiniTest.new_set()

T['build()']['runs at registration when not built'] = function()
	local path = vim.pack.get({ 'mini.misc' }, { info = false })[1].path
	local built ---@type string?
	pack.build('mini.misc', {
		build = function(p)
			built = p
		end,
		is_built = function()
			return false
		end,
	})
	H.eq(built, path)
end

T['build()']['skips when built or not installed'] = function()
	local calls = 0
	local function build()
		calls = calls + 1
	end
	pack.build('mini.misc', {
		build = build,
		is_built = function()
			return true
		end,
	})
	pack.build('rafi-test-not-installed', {
		build = build,
		is_built = function()
			return false
		end,
	})
	pcall(
		vim.api.nvim_del_augroup_by_name,
		'rafi.pack.build.rafi-test-not-installed'
	)
	H.eq(calls, 0)
end

T['build()']['runs on its own PackChanged install/update only'] = function()
	local path = vim.pack.get({ 'mini.misc' }, { info = false })[1].path
	local calls = 0
	pack.build('mini.misc', {
		build = function()
			calls = calls + 1
		end,
	})
	local function fire(name, kind)
		vim.api.nvim_exec_autocmds('PackChanged', {
			data = { spec = { name = name }, kind = kind, path = path },
		})
	end
	fire('mini.misc', 'update')
	fire('mini.misc', 'delete')
	fire('other.nvim', 'install')
	H.eq(calls, 1)
end

T['on_filetype()'] = MiniTest.new_set({
	hooks = {
		post_case = function()
			for _, group in ipairs({ 'rafi.test.old', 'rafi.test.new' }) do
				pcall(vim.api.nvim_del_augroup_by_name, group)
			end
			vim.api.nvim_clear_autocmds({
				event = 'FileType',
				pattern = 'rafitestreset',
			})
			vim.g.rafi_test_ft = nil
			vim.cmd('silent! bwipeout!')
		end,
	},
})

---Count FileType runs of `group` for filetype `ft`.
---@param counts table<string, integer>
---@param group string
---@param ft string
local function count_filetype(counts, group, ft)
	counts[group] = 0
	vim.api.nvim_create_autocmd('FileType', {
		group = vim.api.nvim_create_augroup(group, {}),
		pattern = ft,
		callback = function()
			counts[group] = counts[group] + 1
		end,
	})
end

---Open a buffer of filetype `ft`, wait until the on_filetype loader ran.
---@param ft string
---@param loaded fun(): boolean
local function open_filetype(ft, loaded)
	vim.cmd('enew')
	vim.bo.filetype = ft
	H.eq(vim.wait(1000, loaded, 10), true)
end

T['on_filetype()']['re-fires only the groups the loader added'] = function()
	local counts = {}
	local loaded = false
	count_filetype(counts, 'rafi.test.old', 'rafitestone')
	pack.on_filetype('rafitestone', function()
		count_filetype(counts, 'rafi.test.new', 'rafitestone')
		loaded = true
	end)
	open_filetype('rafitestone', function()
		return loaded
	end)
	H.eq(counts, { ['rafi.test.old'] = 1, ['rafi.test.new'] = 1 })
end

T['on_filetype()']['re-fires groups a Vimscript loader added'] = function()
	local loaded = false
	vim.g.rafi_test_ft = 0
	pack.on_filetype('rafitestvim', function()
		vim.cmd([[
			augroup rafi.test.new
				autocmd FileType rafitestvim let g:rafi_test_ft += 1
			augroup END
		]])
		loaded = true
	end)
	open_filetype('rafitestvim', function()
		return loaded
	end)
	H.eq(vim.g.rafi_test_ft, 1)
end

T['on_filetype()']['skips groups the loader re-fired itself'] = function()
	local counts = {}
	local loaded = false
	pack.on_filetype('rafitesttwo', function()
		count_filetype(counts, 'rafi.test.new', 'rafitesttwo')
		pack.refire_filetype('rafi.test.new')
		loaded = true
	end)
	open_filetype('rafitesttwo', function()
		return loaded
	end)
	H.eq(counts, { ['rafi.test.new'] = 1 })
end

T['on_filetype()']['re-sets the filetype for autocmds without a group'] = function()
	local counts = {}
	local loaded = false
	vim.g.rafi_test_ft = 0
	count_filetype(counts, 'rafi.test.old', 'rafitestreset')
	pack.on_filetype('rafitestreset', function()
		vim.api.nvim_create_autocmd('FileType', {
			pattern = 'rafitestreset',
			callback = function()
				vim.g.rafi_test_ft = vim.g.rafi_test_ft + 1
			end,
		})
		loaded = true
	end)
	open_filetype('rafitestreset', function()
		return loaded
	end)
	H.eq(vim.g.rafi_test_ft, 1)
	H.eq(counts, { ['rafi.test.old'] = 2 })
end

T['on_filetype()']['sources ftplugin files of plugins it added'] = function()
	local dir = vim.fn.tempname()
	vim.fn.mkdir(dir .. '/ftplugin', 'p')
	vim.fn.writefile(
		{ 'let g:rafi_test_ft += 1' },
		dir .. '/ftplugin/rafitestrtp.vim'
	)
	local rtp = vim.o.rtp
	local counts = {}
	local loaded = false
	vim.g.rafi_test_ft = 0
	count_filetype(counts, 'rafi.test.old', 'rafitestrtp')
	-- What `filetype plugin on` defines, which the test instance lacks.
	vim.cmd([[
		augroup filetypeplugin
			autocmd FileType rafitestrtp runtime! ftplugin/<amatch>.vim
		augroup END
	]])
	pack.on_filetype('rafitestrtp', function()
		vim.opt.rtp:append(dir)
		loaded = true
	end)
	local ok, err = pcall(open_filetype, 'rafitestrtp', function()
		return loaded
	end)
	vim.o.rtp = rtp
	vim.api.nvim_del_augroup_by_name('filetypeplugin')
	vim.fn.delete(dir, 'rf')
	assert(ok, err)
	H.eq(vim.g.rafi_test_ft, 1)
	H.eq(counts, { ['rafi.test.old'] = 1 })
end

T['on_filetype()']['redetects untyped buffers when a plugin adds ftdetect'] = function()
	local dir = vim.fn.tempname()
	vim.fn.mkdir(dir .. '/ftdetect', 'p')
	local script = dir .. '/ftdetect/rafitest.vim'
	vim.fn.writefile({
		'autocmd BufNewFile,BufRead *.rafitestdet setfiletype rafitestdet',
	}, script)
	vim.cmd.edit(vim.fn.fnameescape(dir .. '/a.rafitestdet'))
	local buf = vim.api.nvim_get_current_buf()
	H.eq(vim.bo[buf].filetype, '')
	-- Has a filetype that isn't the trigger, so it isn't redetected.
	vim.cmd.edit(vim.fn.fnameescape(dir .. '/b.rafitestdet'))
	local other = vim.api.nvim_get_current_buf()
	vim.bo[other].filetype = 'rafitestother'
	local rtp = vim.o.rtp
	local loaded = false
	pack.on_filetype('rafitestdetect', function()
		-- Like :packadd, which sources ftdetect/ in the filetypedetect group.
		vim.opt.rtp:append(dir)
		vim.cmd.augroup('filetypedetect')
		vim.cmd.source(vim.fn.fnameescape(script))
		vim.cmd.augroup('END')
		loaded = true
	end)
	local ok, err = pcall(open_filetype, 'rafitestdetect', function()
		return loaded
	end)
	vim.o.rtp = rtp
	vim.api.nvim_clear_autocmds({
		group = 'filetypedetect',
		pattern = '*.rafitestdet',
	})
	vim.fn.delete(dir, 'rf')
	assert(ok, err)
	H.eq(vim.bo[buf].filetype, 'rafitestdet')
	H.eq(vim.bo[other].filetype, 'rafitestother')
end

-- vim.pack waits on the event loop while it installs a plugin, so another
-- scheduled loader runs inside the first one.
T['on_filetype()']['runs a loader inside another'] = function()
	local counts = {}
	local inner, outer = false, false
	pack.on_filetype('rafitestouter', function()
		count_filetype(counts, 'rafi.test.new', 'rafitestouter')
		vim.wait(1000, function()
			return inner
		end, 10)
		outer = true
	end)
	pack.on_filetype('rafitestinner', function()
		inner = true
	end)
	-- Separate buffers, :enew would reuse the empty one.
	for _, ft in ipairs({ 'rafitestouter', 'rafitestinner' }) do
		vim.api.nvim_set_current_buf(vim.api.nvim_create_buf(true, false))
		vim.bo.filetype = ft
	end
	H.eq(
		vim.wait(2000, function()
			return outer
		end, 10),
		true
	)
	H.eq(inner, true)
	H.eq(counts, { ['rafi.test.new'] = 1 })
	H.eq(notified, {})
end

T['dev()'] = MiniTest.new_set()

-- A dev/ checkout is loaded like :packadd for plugin/ and doc/ only: on
-- 'runtimepath', plugin/ files sourced (once, even when added twice) and
-- help tags built. Its ftdetect/ and after/ are not loaded.
T['dev()']['loads a checkout like packadd'] = function()
	local dir = vim.fn.stdpath('config') .. '/dev/rafi-test-dev.nvim'
	vim.fn.mkdir(dir .. '/plugin/sub', 'p')
	vim.fn.mkdir(dir .. '/doc', 'p')
	vim.fn.writefile({
		'vim.g.rafi_test_dev = (vim.g.rafi_test_dev or 0) + 1',
	}, dir .. '/plugin/sub/a.lua')
	vim.fn.writefile({ 'let g:rafi_test_dev_vim = 1' }, dir .. '/plugin/b.vim')
	vim.fn.writefile({ '*rafi-test-dev*' }, dir .. '/doc/rafi-test-dev.txt')
	local rtp = vim.o.rtp
	local ok, err = pcall(function()
		pack.dev('rafi-test-dev.nvim', 'https://example.invalid/never')
		pack.dev('rafi-test-dev.nvim', 'https://example.invalid/never')
		H.eq(vim.list_contains(vim.opt.rtp:get(), dir), true)
		H.eq(vim.g.rafi_test_dev, 1)
		H.eq(vim.g.rafi_test_dev_vim, 1)
		H.eq(vim.fn.filereadable(dir .. '/doc/tags'), 1)
	end)
	vim.o.rtp = rtp
	vim.g.rafi_test_dev, vim.g.rafi_test_dev_vim = nil, nil
	vim.fn.delete(dir, 'rf')
	assert(ok, err)
end

return T
