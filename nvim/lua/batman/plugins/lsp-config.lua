return {
	-- Main LSP Configuration
	"neovim/nvim-lspconfig",
	dependencies = {
		{ "williamboman/mason.nvim", opts = {} },
		"williamboman/mason-lspconfig.nvim",
		"WhoIsSethDaniel/mason-tool-installer.nvim",
		{ "j-hui/fidget.nvim", opts = {} },
		"hrsh7th/cmp-nvim-lsp",
	},
	config = function()
		vim.api.nvim_create_autocmd("LspAttach", {
			group = vim.api.nvim_create_augroup("kickstart-lsp-attach", { clear = true }),
			callback = function(event)
				local map = function(keys, func, desc, mode)
					mode = mode or "n"
					vim.keymap.set(mode, keys, func, { buffer = event.buf, desc = "LSP: " .. desc })
				end

				-- Telescope's lsp_definitions is currently broken on Neovim Nightly.
				-- We revert to the native Neovim function, which works perfectly.
				map("gd", vim.lsp.buf.definition, "[G]oto [D]efinition")

				-- These usually still work, but if they crash, change them to vim.lsp.buf... too
				map("gr", require("telescope.builtin").lsp_references, "[G]oto [R]eferences")
				map("gI", require("telescope.builtin").lsp_implementations, "[G]oto [I]mplementation")
				map("<leader>D", require("telescope.builtin").lsp_type_definitions, "Type [D]efinition")
				map("<leader>ds", require("telescope.builtin").lsp_document_symbols, "[D]ocument [S]ymbols")
				map("<leader>ws", require("telescope.builtin").lsp_dynamic_workspace_symbols, "[W]orkspace [S]ymbols")
				map("<leader>rn", vim.lsp.buf.rename, "[R]e[n]ame")
				map("<leader>ca", vim.lsp.buf.code_action, "[C]ode [A]ction", { "n", "x" })
				map("gD", vim.lsp.buf.declaration, "[G]oto [D]eclaration")

				local client = vim.lsp.get_client_by_id(event.data.client_id)
				if client and client:supports_method(vim.lsp.protocol.Methods.textDocument_documentHighlight, { bufnr = event.buf }) then
					local highlight_augroup = vim.api.nvim_create_augroup("kickstart-lsp-highlight", { clear = false })
					vim.api.nvim_create_autocmd({ "CursorHold", "CursorHoldI" }, {
						buffer = event.buf,
						group = highlight_augroup,
						callback = vim.lsp.buf.document_highlight,
					})
					vim.api.nvim_create_autocmd({ "CursorMoved", "CursorMovedI" }, {
						buffer = event.buf,
						group = highlight_augroup,
						callback = vim.lsp.buf.clear_references,
					})
					vim.api.nvim_create_autocmd("LspDetach", {
						group = vim.api.nvim_create_augroup("kickstart-lsp-detach", { clear = true }),
						callback = function(event2)
							vim.lsp.buf.clear_references()
							vim.api.nvim_clear_autocmds({ group = "kickstart-lsp-highlight", buffer = event2.buf })
						end,
					})
				end

				if client and client:supports_method(vim.lsp.protocol.Methods.textDocument_inlayHint, { bufnr = event.buf }) then
					map("<leader>th", function()
						vim.lsp.inlay_hint.enable(not vim.lsp.inlay_hint.is_enabled({ bufnr = event.buf }))
					end, "[T]oggle Inlay [H]ints")
				end
			end,
		})

		local signs = { ERROR = "", WARN = "", INFO = "", HINT = "" }
		local diagnostic_signs = {}
		for type, icon in pairs(signs) do
			diagnostic_signs[vim.diagnostic.severity[type]] = icon
		end
		vim.diagnostic.config({
			signs = { text = diagnostic_signs },
			virtual_text = { source = true, prefix = "  " },
			severity_sort = true,
			underline = true,
			update_in_insert = false,
		})

		local capabilities = vim.lsp.protocol.make_client_capabilities()
		capabilities = vim.tbl_deep_extend("force", capabilities, require("cmp_nvim_lsp").default_capabilities())

		local servers = {
			astro = {},
			bashls = {},
			cssls = {},
			gopls = {},
			jsonls = {},
			taplo = {},
			html = {},
			pyright = {},
			ts_ls = {},
			dockerls = {},
			docker_compose_language_service = {},
			yamlls = {},

			lua_ls = {
				settings = {
					Lua = {
						completion = { callSnippet = "Replace" },
						diagnostics = { disable = { "missing-fields" } },
					},
				},
			},

			eslint = {
				settings = {
					-- This helps eslint find the configuration file
					workingDirectory = { mode = "auto" },
				},
			},
		}

		local ensure_installed = vim.tbl_keys(servers or {})
		vim.list_extend(ensure_installed, {
			"html",
			"pyright",
			"ts_ls",
			"lua_ls",
			"roslyn-language-server",
			"netcoredbg",
			"stylua",
			"typescript-language-server",
			"tailwindcss",
			"eslint_d",
			"docker-language-server",
			"docker-compose-language-service",
			"yaml-language-server",
			"markdownlint",
			"hadolint",
			"yamllint",
			"prettier",
			"csharpier",
			"black",
			"jq",
			"jsonls",
			"jsonlint",
			"isort",
			"shfmt",
		})
		require("mason-tool-installer").setup({ ensure_installed = ensure_installed })

		-- Register settings first: mason-lspconfig enables installed servers itself
		vim.lsp.config("*", { capabilities = capabilities })
		for name, server in pairs(servers) do
			vim.lsp.config(name, server)
		end

		-- C#: the stock config only starts inside a project, so fall back to the
		-- file's own folder to get suggestions in loose .cs files too
		local roslyn_root = vim.lsp.config.roslyn_ls.root_dir
		vim.lsp.config("roslyn_ls", {
			root_dir = function(bufnr, on_dir)
				local found = false
				roslyn_root(bufnr, function(dir)
					found = true
					on_dir(dir)
				end)
				local name = vim.api.nvim_buf_get_name(bufnr)
				if not found and name ~= "" then
					on_dir(vim.fs.dirname(name))
				end
			end,
		})

		-- OmniSharp may still be installed; don't run it next to Roslyn
		require("mason-lspconfig").setup({ automatic_enable = { exclude = { "omnisharp" } } })
	end,
}
