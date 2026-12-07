return { -- CSS: css-lsp (LSP), prettier (format), 2-space indent. No debugger applies.
{
    "nvim-treesitter/nvim-treesitter",
    opts = {
        ensure_installed = {"css", "scss"}
    }
}, {
    name = "shell-lang-css",
    dir = vim.fn.stdpath("config"),
    lazy = true,
    init = function()
        local m = require("shell_managed")
        m.fmt({
            css = {"prettier"},
            scss = {"prettier"},
            less = {"prettier"}
        })
        m.ft({"css", "scss", "less"}, {
            shiftwidth = 2,
            tabstop = 2,
            softtabstop = 2,
            expandtab = true
        }, {})
    end
}}
