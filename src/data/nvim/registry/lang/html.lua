return { -- HTML: html-lsp (LSP), prettier (format), 2-space indent. No debugger applies.
{
    "nvim-treesitter/nvim-treesitter",
    opts = {
        ensure_installed = {"html"}
    }
}, {
    name = "shell-lang-html",
    dir = vim.fn.stdpath("config"),
    lazy = true,
    init = function()
        local m = require("shell_managed")
        m.fmt({
            html = {"prettier"}
        })
        m.ft({"html"}, {
            shiftwidth = 2,
            tabstop = 2,
            softtabstop = 2,
            expandtab = true
        }, {})
    end
}}
