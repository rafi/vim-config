-- Stylus syntax, indent and completion

-- Its plugin/ is heavy, add on first stylus buffer (Neovim detects the ft).
-- on_filetype then sources its syntax, indent and ftplugin files.
require('rafi.pack').on_filetype('stylus', function()
	vim.pack.add({ 'https://github.com/iloginow/vim-stylus' })
end)
