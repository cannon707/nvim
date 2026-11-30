-- Ember dependency is currently a mess. This only works for typescript project
-- vim.pack.add({
-- 	{
-- 		src = "https://github.com/nvim-treesitter/nvim-treesitter",
-- 		branch = "main",
-- 		data = {
-- 			run = function(_)
-- 				vim.cmd("TSUpdate")
-- 			end,
-- 		},
-- 	},
--     { src = "https://github.com/NullVoxPopuli/ember.nvim" },
-- })
--
-- --tell neovim about these file extensions
-- vim.filetype.add({
--     extension = {
--         tsx = "typescript.tsx",
--         jsx = "javascript.jsx",
--         hbs = "html.handlebars",
--         handlebars = "html.handlebars",
--     },
-- })
--
-- require('ember.nvim').config()

-- ============================================================
-- Treesitter
-- ============================================================

-- Parser revisions pinned by ember.nvim
local parser_revisions = {
	glimmer = {
		url = "https://github.com/ember-tooling/tree-sitter-glimmer",
		revision = "c67a73679db2945a686ca45d3e5318d86138e72a",
	},
	glimmer_javascript = {
		url = "https://github.com/ember-tooling/tree-sitter-glimmer-javascript",
		revision = "d9cf7a2f1dad3c6b660148eaf77e955d418fdb8b",
	},
	glimmer_typescript = {
		url = "https://github.com/ember-tooling/tree-sitter-glimmer-typescript",
		revision = "12d98944c1d5077b957cbdb90d663a7c4d50118c",
	},
}

vim.api.nvim_create_autocmd("User", {
	pattern = "TSUpdate",
	callback = function()
		local parsers = require("nvim-treesitter.parsers")
		for lang, info in pairs(parser_revisions) do
			if parsers[lang] then
				parsers[lang].install_info = {
					url = info.url,
					revision = info.revision,
				}
			end
		end
	end,
})

local treesitter = require("nvim-treesitter")
local languages = {
	-- Web Languages
	"javascript",
	"typescript",
	"html",
	"css",
	"regex",
	-- Web Framework Languages
	"glimmer",
	"glimmer_javascript",
	"glimmer_typescript",
	-- Documentation Languages
	"markdown",
	"markdown_inline",
	-- "help", -- missing?
	-- "comment", -- slow?
	"jsdoc",
}

-- Existing parsers can outlive their query files after a plugin migration.
-- nvim-treesitter.install() skips those parsers, so force only the languages
-- whose queries are actually missing.
local query_dir = require("nvim-treesitter.config").get_install_dir("queries")
local missing_queries = {}
for _, language in ipairs(languages) do
	if not vim.uv.fs_stat(vim.fs.joinpath(query_dir, language)) then
		missing_queries[#missing_queries + 1] = language
	end
end

local complete_languages = {}
for _, language in ipairs(languages) do
	if not vim.list_contains(missing_queries, language) then
		complete_languages[#complete_languages + 1] = language
	end
end

if #complete_languages > 0 then
	treesitter.install(complete_languages)
end
if #missing_queries > 0 then
	treesitter.install(missing_queries, { force = true })
end

vim.treesitter.language.register("glimmer_javascript", "gjs")
vim.treesitter.language.register("glimmer_typescript", "gts")
vim.treesitter.language.register("glimmer", "hbs")

vim.api.nvim_create_autocmd("FileType", {
	pattern = {
		"javascript",
		"typescript",
		"html",
		"css",
		"handlebars",
		"glimmer",
		"javascript.glimmer",
		"typescript.glimmer",
		"markdown",
	},
	callback = function(args)
		--pcall(vim.treesitter.start(), args.buf)
		vim.bo[args.buf].indentexpr = "v:lua.require'nvim-treesitter'.indentexpr()"
	end,
})

-- ============================================================
-- LSP
-- ============================================================

-- local utils = require('ember.lsp.utils')

-- do I actually need all this? Does the lsp not do some of this for me
local tsFiletypes = {
	"typescript",
	"javascript",
	"typescript.glimmer",
	"javascript.glimmer",
	"typescript.tsx",
	"javascript.jsx",
}
local allFiletypes = {
	"typescript",
	"javascript",
	"typescript.glimmer",
	"javascript.glimmer",
	"typescript.tsx",
	"javascript.jsx",
	"html.handlebars",
	"handlebars",
}

vim.lsp.config("ts_ls", {
	root_dir = function(bufnr, on_dir)
		-- look for either tsconfig or package.json
		local rootDir = vim.fs.root(bufnr, {
			"tsconfig.json",
			"jsconfig.json",
			"package.json",
		})

		if not rootDir then
			return nil
		end

		local function readFile(filePath)
			local file = io.open(filePath, "r")

			if not file then
				return nil
			end

			local contents = file:read("*all")
			file:close()

			return contents
		end

		local contents = readFile(rootDir .. "/tsconfig.json") or ""
		local manifest = readFile(rootDir .. "/package.json") or ""

		-- Detect TypeScript 7 content mappers
		local hasContentMappers = string.find(contents, '"contentMappers"')

		local info = {
			isContentMapper = not not hasContentMappers,
			rootDir = rootDir,
		}

		if info.isContentMapper then
			return nil
		end

		on_dir(info.rootDir)
	end,

	settings = {
		hostInfo = "neovim native TS LS",
		maxTsServerMemory = 8000,
	},

	init_options = {
		tsserver = {
			logVerbosity = "verbose",
			logDirectory = vim.fn.stdpath("cache") .. "/tsserver",
		},

		preferences = {
			disableAutomaticTypingAcquisition = true,
			importModuleSpecifierPreference = "shortest",
			importModuleSpecifierEnding = "auto",
		},

		plugins = (function()
			local result = vim.system({
				"pnpm",
				"list",
				"-g",
				"--json",
				"@glint/tsserver-plugin",
			}, { text = true }):wait()

			if result.code ~= 0 then
				vim.notify("Failed to locate Glint plugin", vim.log.levels.ERROR)
				return {}
			end

			local packages = vim.json.decode(result.stdout)
			local plugin_path = packages[1].dependencies["@glint/tsserver-plugin"].path

			-- Install globally if missing
			if vim.fn.isdirectory(plugin_path) == 0 then
				vim.notify("Installing @glint/tsserver-plugin globally...")

				local result = vim.system({
					"pnpm",
					"add",
					"-g",
					"@glint/tsserver-plugin",
				}, { text = true }):wait()

				if result.code ~= 0 then
					vim.notify(
						"Failed to install Glint plugin: " .. (result.stderr or result.stdout or ""),
						vim.log.levels.ERROR
					)
					return {}
				end

				local command_for_package_path = vim.system({
					"pnpm",
					"list",
					"-g",
					"--json",
					"@glint/tsserver-plugin",
				}, { text = true }):wait()

				if command_for_package_path.code ~= 0 then
					vim.notify("Could not locate Glint plugin after install", vim.log.levels.ERROR)
					return {}
				end

				local package_found = vim.json.decode(command_for_package_path.stdout)
				plugin_path = package_found[1].dependencies["@glint/tsserver-plugin"].path
			end

			return {
				{
					name = "@glint/tsserver-plugin",
					location = plugin_path,
					languages = tsFiletypes,
					enableForWorkspaceTypeScriptVersions = true,
					configNamespace = "typescript",
				},
			}
		end)(),
	},

	filetypes = tsFiletypes,
})

-- TypeScript 7's native LSP (nvim-lspconfig's `tsc`), for projects that
-- declare `contentMappers` in tsconfig.json (e.g. ember-content-mapper).
-- The mapper transforms gts/gjs for TypeScript itself, so ts_ls and glint
-- both stay detached in these projects (see lsp/utils.lua).
vim.lsp.config("tsc", {
	root_dir = function(bufnr, on_dir)
		-- Find tsconfig.json
		local rootDir = vim.fs.root(bufnr, { "tsconfig.json" })

		local function readFile(filePath)
			local file = io.open(filePath, "r")

			if not file then
				return nil
			end

			local contents = file:read("*all")
			file:close()

			return contents
		end

		---@type string
		local contents = readFile(rootDir .. "/tsconfig.json") or ""

		local hasContentMappers = string.find(contents, '"contentMappers"')

		if not hasContentMappers then
			return nil
		end

		on_dir(rootDir)
	end,
	filetypes = tsFiletypes,

	-- Resolve the workspace TypeScript executable.
	cmd = function(dispatchers, config)
		local cmd = "tsc"
		local root = (config or {}).root_dir

		if root then
			local localBin = vim.fs.joinpath(root, "node_modules/.bin/tsc")

			if vim.fn.executable(localBin) == 1 then
				cmd = localBin
			end
		end

		return vim.lsp.rpc.start({ cmd, "--lsp", "--stdio" }, dispatchers)
	end,
	init_options = {
		-- Content mappers spawn processes declared by the project, so TypeScript
		-- requires this explicit opt-in (VS Code sends it for trusted workspaces).
		runExternalCode = true,
	},
	get_language_id = function(_, filetype)
		if filetype == "typescript.glimmer" then
			return "typescript"
		end

		if filetype == "javascript.glimmer" then
			return "javascript"
		end

		return filetype
	end,
})

vim.lsp.config("eslint", {
	filetypes = {
		"javascript",
		"javascript.glimmer",
		"typescript",
		"typescript.glimmer",
	},
})

vim.lsp.config("ts_ls_ember", {
	cmd = { "typescript-language-server", "--stdio" },

	filetypes = {
		"javascript",
		"javascript.glimmer",
	},

	root_dir = function(bufnr, on_dir)
		local root_dir = vim.fs.root(bufnr, {
			"ember-cli-build.js",
			"package.json",
		})

		if root_dir then
			on_dir(root_dir)
		end
	end,

	settings = {
		hostInfo = "neovim Ember JavaScript",
		maxTsServerMemory = 8000,
	},

	init_options = {
		tsserver = {
			logVerbosity = "verbose",
			logDirectory = vim.fn.stdpath("cache") .. "/tsserver-ember",
		},

		preferences = {
			disableAutomaticTypingAcquisition = true,
			importModuleSpecifierPreference = "shortest",
			importModuleSpecifierEnding = "auto",
		},
	},
})

vim.lsp.config("ember", {
	cmd = { "ember-language-server", "--stdio" },

	filetypes = {
		"handlebars",
		"javascript",
		"javascript.glimmer",
	},

	root_markers = {
		"ember-cli-build.js",
		".git",
	},
	-- get_language_id = function(_, filetype)
	-- 	local language_ids = {
	-- 		["javascript.glimmer"] = "glimmer-js",
	-- 		["typescript.glimmer"] = "glimmer-ts",
	-- 	}
	--
	-- 	return language_ids[filetype] or filetype
	-- end,
})

local function start_parser(parser)
	local bufnr = vim.api.nvim_get_current_buf()

	local ok, err = pcall(vim.treesitter.start, bufnr, parser)

	if not ok then
		vim.notify("Failed to start Treesitter parser '" .. parser .. "': " .. tostring(err), vim.log.levels.ERROR)
		return
	end

	vim.notify("Started Treesitter parser: " .. parser)
end

vim.api.nvim_create_user_command("EmberLsp", function()
	start_parser("glimmer_javascript")
	vim.lsp.enable("eslint")
	vim.lsp.enable("ts_ls_ember")
	vim.lsp.enable("ember")
end, {})

vim.api.nvim_create_user_command("GlimmerHbs", function()
	start_parser("glimmer")
end, {})

vim.api.nvim_create_user_command("GlimmerJs", function()
	start_parser("glimmer_javascript")
	vim.lsp.enable("ts_ls")
end, {})

vim.api.nvim_create_user_command("GlimmerTs", function()
	start_parser("glimmer_typescript")
	vim.lsp.enable("ts_ls")
end, {})

vim.api.nvim_create_user_command("GlimmerTs7", function()
	start_parser("glimmer_typescript")
	vim.lsp.enable("tsc")
end, {})

vim.api.nvim_create_user_command("InspectEmber", function()
	local client_name = "ember"
	local client = vim.lsp.get_clients({ name = client_name })

	if #client == 0 then
		vim.notify("No active LSP clients found with this name: " .. client_name, vim.log.levels.WARN)
		return
	end

	-- Create a temporary buffer to show the configuration
	local buf = vim.api.nvim_create_buf(false, true)
	local win = vim.api.nvim_open_win(buf, true, {
		relative = "editor",
		width = math.floor(vim.o.columns * 0.75),
		height = math.floor(vim.o.lines * 0.90),
		col = math.floor(vim.o.columns * 0.125),
		row = math.floor(vim.o.lines * 0.05),
		style = "minimal",
		border = "rounded",
		title = " " .. (client_name:gsub("^%l", string.upper)) .. ": LSP Configuration ",
		title_pos = "center",
	})

	local lines = {}
	for i, this_client in ipairs(client) do
		if i > 1 then
			table.insert(lines, string.rep("-", 80))
		end
		table.insert(lines, "Client: " .. this_client.name)
		table.insert(lines, "ID: " .. this_client.id)
		table.insert(lines, "")
		table.insert(lines, "Configuration:")

		local config_lines = vim.split(vim.inspect(this_client.config), "\n")
		vim.list_extend(lines, config_lines)
	end

	-- Set the lines in the buffer
	vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)

	-- Set buffer options
	vim.bo[buf].modifiable = false
	vim.bo[buf].filetype = "lua"
	vim.bo[buf].bh = "delete"

	vim.api.nvim_buf_set_keymap(buf, "n", "q", ":q<CR>", { noremap = true, silent = true })
end, {})
