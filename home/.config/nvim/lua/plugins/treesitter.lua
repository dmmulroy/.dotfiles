local parser_languages = {
	"bash",
	"blood",
	"css",
	"gleam",
	"go",
	"html",
	"javascript",
	"json",
	"lua",
	"markdown",
	"markdown_inline",
	"ocaml",
	"ocaml_interface",
	"rust",
	"svelte",
	"terraform",
	"tsx",
	"typescript",
	"vimdoc",
	"yaml",
	"zig",
}

-- nvim-treesitter doesn't ship Blood. It rebuilds its parser table before every
-- install/update and fires User TSUpdate, so the parser is registered there.
local function register_blood_parser()
	vim.api.nvim_create_autocmd("User", {
		group = vim.api.nvim_create_augroup("dmmulroy-blood-parser", { clear = true }),
		pattern = "TSUpdate",
		callback = function()
			require("nvim-treesitter.parsers").blood = {
				install_info = { url = "https://github.com/anomalyco/tree-sitter-blood" },
			}
		end,
	})
end

local function install_missing_parsers()
	local treesitter = require("nvim-treesitter")
	local installed = {}

	for _, language in ipairs(treesitter.get_installed()) do
		installed[language] = true
	end

	local missing = vim.tbl_filter(function(language)
		return not installed[language]
	end, parser_languages)

	if #missing > 0 then
		-- `dot` waits for this task when it installs Neovim's plugins headless
		_G.dmmulroy_parser_install = treesitter.install(missing)
	end
end

return {
	{
		"nvim-treesitter/nvim-treesitter",
		branch = "main",
		lazy = false,
		-- Installs happen in config (install_missing_parsers); installing here too
		-- races it on first bootstrap and leaves half-written ~/.cache/nvim/tree-sitter-* dirs.
		build = ":TSUpdate",
		config = function()
			require("nvim-treesitter").setup({})
			register_blood_parser()
			install_missing_parsers()
		end,
	},
	{
		"nvim-treesitter/nvim-treesitter-textobjects",
		branch = "main",
		dependencies = { "nvim-treesitter/nvim-treesitter" },
		config = function()
			require("nvim-treesitter-textobjects").setup({
				select = {
					lookahead = true,
				},
				move = {
					set_jumps = true,
				},
			})
		end,
	},
	{
		"nvim-treesitter/nvim-treesitter-context",
		dependencies = { "nvim-treesitter/nvim-treesitter" },
		config = function()
			local tsc = require("treesitter-context")

			tsc.setup({
				enable = false,
				max_lines = 1,
				trim_scope = "inner",
			})
		end,
	},
}
