return { -- Java: jdtls (LSP), google-java-format. DAP needs nvim-jdtls and is not preset.
{
    "nvim-treesitter/nvim-treesitter",
    opts = {
        ensure_installed = {"java"}
    }
}, {
    name = "shell-lang-java",
    dir = vim.fn.stdpath("config"),
    lazy = true,
    init = function()
        local m = require("shell_managed")
        m.fmt({
            java = {"google-java-format"}
        })
        m.ft({"java"}, {
            shiftwidth = 4,
            tabstop = 4,
            softtabstop = 4,
            expandtab = true,
            colorcolumn = "100"
        }, {{"<leader>lv", function()
            vim.lsp.buf.code_action({
                context = {
                    only = {"source.organizeImports"}
                },
                apply = true
            })
        end, "Java: organize imports"}})
        -- Debugging Java needs nvim-jdtls with java-debug-adapter; not set up here (see docs/features/nvim.md).
    end
}}
