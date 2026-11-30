vim.lsp.config("lua_ls", {
	settings = {
		Lua = {
			runtime = {
				-- Tell the language server which version of Lua you're using (most likely LuaJIT in the case of Neovim)
				version = "LuaJIT",
			},
			diagnostics = { globals = { "vim" } },
			workspace = {
				checkThirdParty = false,
				library = vim.api.nvim_get_runtime_file("", true),
			},
			telemetry = { enable = false },
		},
	},
})

-- yamlls complains with warnings about these filetypes that neovim doesn't
-- know about. This is to keep the warnings quiet
vim.filetype.add({
	extension = {
		["yaml.docker-compose"] = "yaml.docker-compose",
		["yaml.gitlab"] = "yaml.gitlab",
		["yaml.helm-values"] = "yaml.helm-values",
	},
})

vim.lsp.config("marksman", {
	cmd = { "marksman", "server" },
	filetypes = { "markdown" },
	root_markers = { ".marksman.toml", ".git" },
})

vim.lsp.enable({
	"lua_ls",
	"yamlls",
	"marksman",
})

vim.api.nvim_create_autocmd("LspAttach", {
	callback = function(args)
		local bufnr = args.buf
		local map = function(mode, lhs, rhs, desc)
			vim.keymap.set(mode, lhs, rhs, { buffer = bufnr, desc = desc })
		end

		map("n", "K", vim.lsp.buf.hover, "LSP Hover")
		map("n", "gd", vim.lsp.buf.definition, "Go to definition")
		map("n", "gD", vim.lsp.buf.declaration, "Go to declaration")
		map("n", "gi", vim.lsp.buf.implementation, "Go to implementation")
		map("n", "<leader>vrr", vim.lsp.buf.references, "References")
		map("n", "<leader>vrn", vim.lsp.buf.rename, "Rename symbol")
		map("n", "<leader>vca", vim.lsp.buf.code_action, "Code action")
	end,
})
