-- Vue: vue_ls (hybrid mode) plus vtsls with @vue/typescript-plugin
-- The vtsls plugin and `vue` filetype are set in after/lsp/vtsls.lua. Enable
-- lang.typescript too for vtsls keymaps. mason-lspconfig installs
-- vue-language-server for vue_ls, and vtsls loads its @vue/language-server.
require('rafi.util.lang').add({
	servers = {
		vue_ls = true,
		vtsls = true,
	},
})
