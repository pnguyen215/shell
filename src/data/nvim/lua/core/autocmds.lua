-- Autocommands, grouped so that re-sourcing does not duplicate them.
local function group(name)
    return vim.api.nvim_create_augroup("user_" .. name, {
        clear = true
    })
end

vim.api.nvim_create_autocmd("TextYankPost", {
    group = group("yank"),
    desc = "Highlight yanked text",
    callback = function()
        vim.hl.on_yank()
    end
})

vim.api.nvim_create_autocmd("BufReadPost", {
    group = group("last_position"),
    desc = "Jump to the last cursor position",
    callback = function(ev)
        local mark = vim.api.nvim_buf_get_mark(ev.buf, '"')
        if mark[1] > 0 and mark[1] <= vim.api.nvim_buf_line_count(ev.buf) then
            pcall(vim.api.nvim_win_set_cursor, 0, mark)
        end
    end
})

vim.api.nvim_create_autocmd("VimResized", {
    group = group("resize"),
    desc = "Keep splits equal after a resize",
    command = "tabdo wincmd ="
})

vim.api.nvim_create_autocmd("BufWritePre", {
    group = group("mkdir"),
    desc = "Create missing parent directories on save",
    callback = function(ev)
        if ev.match:match("^%w%w+:[\\/][\\/]") then
            return
        end
        vim.fn.mkdir(vim.fn.fnamemodify(vim.uv.fs_realpath(ev.match) or ev.match, ":p:h"), "p")
    end
})
