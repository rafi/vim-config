-- Seamless navigation between Tern panes and vim splits
local pack = require('rafi.pack')

-- Inside tmux the editor.tmux-navigator extra owns these keys.
if vim.env.TMUX or not vim.env.TERN_PANE then
	return
end

-- Eager: the maps must work immediately.
vim.pack.add({
	{
		src = 'https://github.com/smart-splits-nvim/smart-splits.nvim',
		version = vim.version.range('3.*'),
	},
	'https://github.com/ayamir/smart-splits-backend-tern',
})

---Whether Tern's "At the edge of a tab" setting (`focus_edge`) is Wrap.
---Asking Tern for its settings path is slow, so the result is kept.
---To pick up a changed setting, `:unlet g:rafi_tern_wraps` or restart.
---@return boolean
local function wraps()
	if vim.g.rafi_tern_wraps ~= nil then
		return vim.g.rafi_tern_wraps
	end
	local ok, settings = pcall(function()
		local out = vim.system({ vim.env.TERN_EXE or 'tern', 'plugin', 'dir' }, { text = true }):wait()
		local path = vim.fs.joinpath(vim.fs.dirname(vim.trim(out.stdout)), 'settings.json')
		return vim.json.decode(table.concat(vim.fn.readfile(path), '\n'))
	end)
	vim.g.rafi_tern_wraps = ok and settings.focus_edge == 'Wrap'
	return vim.g.rafi_tern_wraps
end

local tern = require('smart-splits-backend-tern')

-- The backend goes to the neighboring tab at the edge, even when `at_edge` is
-- `stop` or `wrap`. An infinite step never finds a tab.
require('smart-splits-backend-tern.layout').tab_steps = {
	left = math.huge,
	down = math.huge,
	up = math.huge,
	right = math.huge,
}

require('smart-splits').setup({
	move = {
		-- Wrap to the opposite Tern pane, or to a vim split if there is none.
		at_edge = function(ctx)
			if wraps() and not tern.move(ctx.direction, { at_edge = 'wrap' }) then
				ctx.wrap()
			end
		end,
	},
	mux = { backend = 'smart-splits-backend-tern' },
})

local function map()
	local splits = require('smart-splits')
	-- stylua: ignore start
	vim.keymap.set({ 'n', 't' }, '<C-h>', splits.move_cursor_left, { desc = 'Go to Left Window' })
	vim.keymap.set({ 'n', 't' }, '<C-j>', splits.move_cursor_down, { desc = 'Go to Lower Window' })
	vim.keymap.set({ 'n', 't' }, '<C-k>', splits.move_cursor_up, { desc = 'Go to Upper Window' })
	vim.keymap.set({ 'n', 't' }, '<C-l>', splits.move_cursor_right, { desc = 'Go to Right Window' })
	-- stylua: ignore end
end

pack.on_keymaps(map)
