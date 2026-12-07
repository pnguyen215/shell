-- Diagnostic display, shared by every language server and linter.
vim.diagnostic.config({
    severity_sort = true,
    update_in_insert = false,
    float = {
        border = "rounded",
        source = true
    },
    virtual_text = {
        spacing = 2,
        source = "if_many"
    },
    signs = true
})
