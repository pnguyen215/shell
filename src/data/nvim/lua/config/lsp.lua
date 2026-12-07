-- Language server setup (Neovim 0.11+ API). Servers are installed by Mason from the tool list
-- (shell::nvim::tools::sync) and enabled by mason-lspconfig; this file holds what they share.
-- Per-server settings: add `vim.lsp.config("<server>", { settings = {...} })` in lua/user/init.lua.
local ok_blink, blink = pcall(require, "blink.cmp")
vim.lsp.config("*", {
    capabilities = ok_blink and blink.get_lsp_capabilities() or vim.lsp.protocol.make_client_capabilities()
})

vim.api.nvim_create_autocmd("LspAttach", {
    group = vim.api.nvim_create_augroup("user_lsp_attach", {
        clear = true
    }),
    callback = function(ev)
        local function map(keys, fn, desc)
            vim.keymap.set("n", keys, fn, {
                buffer = ev.buf,
                desc = "LSP: " .. desc
            })
        end
        map("gd", vim.lsp.buf.definition, "Go to definition")
        map("gD", vim.lsp.buf.declaration, "Go to declaration")
        map("gr", vim.lsp.buf.references, "References")
        map("gi", vim.lsp.buf.implementation, "Implementation")
        map("K", vim.lsp.buf.hover, "Hover")
        map("<leader>rn", vim.lsp.buf.rename, "Rename")
        map("<leader>ca", vim.lsp.buf.code_action, "Code action")
        map("<leader>ih", function()
            vim.lsp.inlay_hint.enable(not vim.lsp.inlay_hint.is_enabled({
                bufnr = ev.buf
            }), {
                bufnr = ev.buf
            })
        end, "Toggle inlay hints")
    end
})
