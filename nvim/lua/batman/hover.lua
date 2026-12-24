-- Show LSP info (and any error) when the mouse rests on a word, like VS Code.
-- K still works for the word under the cursor.
local delay_ms = 500
local timer = assert(vim.uv.new_timer())
local float, last

local function close()
	if float and vim.api.nvim_win_is_valid(float) then
		vim.api.nvim_win_close(float, true)
	end
	float = nil
end

local function show(pos)
	local win, row, col = pos.winid, pos.line - 1, pos.column - 1
	if not vim.api.nvim_win_is_valid(win) or vim.fn.mode() ~= "n" then
		return
	end
	local buf = vim.api.nvim_win_get_buf(win)
	if vim.bo[buf].buftype ~= "" then
		return
	end
	local text = vim.api.nvim_buf_get_lines(buf, row, row + 1, false)[1]
	-- Nothing to show on blank space or past the end of the line
	if not text or col >= #text or text:sub(col + 1, col + 1):match("%s") then
		return
	end

	local lines = {}
	for _, d in ipairs(vim.diagnostic.get(buf, { lnum = row })) do
		if col >= d.col and (d.end_lnum > row or col < d.end_col) then
			vim.list_extend(lines, vim.split("**Problem:** " .. d.message, "\n"))
		end
	end

	local target = last
	local function open()
		if target ~= last or #lines == 0 then
			return
		end
		close()
		_, float = vim.lsp.util.open_floating_preview(lines, "markdown", {
			relative = "mouse",
			border = "rounded",
			max_width = 80,
			max_height = 20,
			focusable = false,
		})
	end

	local client = vim.lsp.get_clients({ bufnr = buf, method = "textDocument/hover" })[1]
	if not client then
		return open()
	end
	client:request("textDocument/hover", {
		textDocument = { uri = vim.uri_from_bufnr(buf) },
		position = { line = row, character = vim.str_utfindex(text, client.offset_encoding, col) },
	}, function(_, result)
		if result and result.contents then
			if #lines > 0 then
				table.insert(lines, "---")
			end
			vim.list_extend(lines, vim.lsp.util.convert_input_to_markdown_lines(result.contents))
		end
		open()
	end, buf)
end

vim.o.mousemoveevent = true
vim.keymap.set("n", "<MouseMove>", function()
	local pos = vim.fn.getmousepos()
	local key = pos.winid .. ":" .. pos.line .. ":" .. pos.column
	if key == last then
		return
	end
	-- Don't close the popup while the mouse is over it
	if pos.winid == float then
		return
	end
	last = key
	close()
	timer:stop()
	if pos.winid ~= 0 and pos.line > 0 then
		timer:start(delay_ms, 0, vim.schedule_wrap(function()
			show(pos)
		end))
	end
end, { desc = "Hover info under the mouse" })
