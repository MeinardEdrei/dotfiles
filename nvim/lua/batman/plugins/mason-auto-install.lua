-- Installs a language server or formatter the first time you open a matching
-- file, without asking, and updates it when Mason's registry has a newer one.
-- To support another language, add its package name (as shown in :Mason).
-- Always give `filetypes`: without them a formatter installs on any file.
local packages = {
	{ "clangd", filetypes = { "c", "cpp" } },
	{ "clang-format", filetypes = { "c", "cpp" } },
	{ "rust-analyzer", filetypes = { "rust" } }, -- formats with rustfmt from your toolchain
	{ "jdtls", filetypes = { "java" } },
	{ "kotlin-language-server", filetypes = { "kotlin" } },
	{ "ktlint", filetypes = { "kotlin" } },
	{ "intelephense", filetypes = { "php" } },
	{ "pretty-php", filetypes = { "php" } },
	{ "ruby-lsp", filetypes = { "ruby" } },
	{ "rubocop", filetypes = { "ruby" } },
	{ "svelte-language-server", filetypes = { "svelte" } },
	{ "prettier", filetypes = { "svelte", "graphql" } },
	{ "prisma-language-server", filetypes = { "prisma" } },
	{ "graphql-language-service-cli", filetypes = { "graphql" } },
	{ "terraform-ls", filetypes = { "terraform" } },
	{ "zls", filetypes = { "zig" } },
	{ "lemminx", filetypes = { "xml" } },
	{ "marksman", filetypes = { "markdown" } },
}

return {
	"owallb/mason-auto-install.nvim",
	dependencies = { "williamboman/mason.nvim", "neovim/nvim-lspconfig" },
	opts = { packages = packages },
}
