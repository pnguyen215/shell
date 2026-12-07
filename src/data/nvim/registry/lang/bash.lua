return { -- Bash and shell scripts: bash-language-server, shfmt, shellcheck, 2-space indent.
{
    "nvim-treesitter/nvim-treesitter",
    opts = {
        ensure_installed = {"bash"}
    }
}, {
    name = "shell-lang-bash",
    dir = vim.fn.stdpath("config"),
    lazy = true,
    init = function()
        local m = require("shell_managed")
        m.fmt({
            sh = {"shfmt"},
            bash = {"shfmt"}
        })
        m.lint({
            sh = {"shellcheck"},
            bash = {"shellcheck"}
        })
        m.ft({"sh", "bash"}, {
            shiftwidth = 2,
            tabstop = 2,
            softtabstop = 2,
            expandtab = true
        }, {{"<leader>lb", "<cmd>split | terminal bash %<cr>", "Bash: run script"}})
    end
}}
