return { -- React (JSX/TSX): reuses the JavaScript toolchain, adds tsx parsing and organize-imports.
{
    "nvim-treesitter/nvim-treesitter",
    opts = {
        ensure_installed = {"tsx", "javascript", "typescript"}
    }
}, {
    name = "shell-lang-react",
    dir = vim.fn.stdpath("config"),
    lazy = true,
    init = function()
        local m = require("shell_managed")
        m.fmt({
            javascriptreact = {"prettier"},
            typescriptreact = {"prettier"}
        })
        m.lint({
            javascriptreact = {"eslint_d"},
            typescriptreact = {"eslint_d"}
        })
        m.ft({"javascriptreact", "typescriptreact"}, {
            shiftwidth = 2,
            tabstop = 2,
            softtabstop = 2,
            expandtab = true
        }, {{"<leader>lo", function()
            vim.lsp.buf.code_action({
                context = {
                    only = {"source.organizeImports"}
                },
                apply = true
            })
        end, "React: organize imports"}})
    end
}}
