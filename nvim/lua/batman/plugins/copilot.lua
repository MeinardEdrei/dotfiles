-- GitHub Copilot: gray "ghost text" suggestions while typing. Sign in once with
-- :Copilot auth. Tab accepts when the completion list is closed, Alt+L always.
return {
	"zbirenbaum/copilot.lua",
	cmd = "Copilot",
	event = "InsertEnter",
	opts = {
		suggestion = {
			auto_trigger = true,
			keymap = { accept = "<M-l>", next = "<M-]>", prev = "<M-[>", dismiss = "<C-]>" },
		},
		panel = { enabled = false },
		-- Keep secrets out: never send .env files to Copilot
		should_attach = function(bufnr, bufname)
			if vim.fs.basename(bufname):match("^%.env") then
				return false
			end
			return require("copilot.config.should_attach").default(bufnr, bufname)
		end,
	},
}
