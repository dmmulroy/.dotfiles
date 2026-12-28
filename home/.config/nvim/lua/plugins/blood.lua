-- Blood's official Neovim files (indent, ftplugin, highlight and fold queries).
-- The parser is registered in treesitter.lua, `blood lsp` in lsp.lua.
return {
	{
		"anomalyco/blood",
		name = "blood.nvim",
		lazy = false,
		config = function(plugin)
			-- The plugin is a subdirectory of the language repo. lazy.nvim only adds
			-- the repo root to the runtimepath and only sources ftdetect/ from there.
			vim.opt.rtp:append(plugin.dir .. "/editors/nvim")
			vim.filetype.add({ extension = { blood = "blood" } })
		end,
	},
}
