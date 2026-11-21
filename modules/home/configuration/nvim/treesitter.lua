-- Treesitter
-- nvim-treesitter's main branch only manages parsers (here from Nix); Neovim starts highlighting per buffer.
-- pcall: filetypes without a parser keep the regular syntax highlighting.
vim.api.nvim_create_autocmd("FileType", {
	callback = function()
		pcall(vim.treesitter.start)
	end,
})
