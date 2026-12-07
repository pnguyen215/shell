return { -- Python: pyright (LSP), ruff (format and lint), debugpy (DAP), 4-space indent.
{
    "nvim-treesitter/nvim-treesitter",
    opts = {
        ensure_installed = {"python", "toml"}
    }
}, {
    name = "shell-lang-python",
    dir = vim.fn.stdpath("config"),
    lazy = true,
    init = function()
        local m = require("shell_managed")
        m.fmt({
            python = {"ruff_format"}
        })
        m.lint({
            python = {"ruff"}
        })
        m.ft({"python"}, {
            shiftwidth = 4,
            tabstop = 4,
            softtabstop = 4,
            expandtab = true,
            colorcolumn = "88"
        }, {{"<leader>lp", "<cmd>split | terminal python3 %<cr>", "Python: run file"}})
        m.dap(function(dap)
            local py = vim.fn.stdpath("data") .. "/mason/packages/debugpy/venv/bin/python"
            dap.adapters.python = {
                type = "executable",
                command = py,
                args = {"-m", "debugpy.adapter"}
            }
            dap.configurations.python = dap.configurations.python or {{
                type = "python",
                request = "launch",
                name = "Launch file",
                program = "${file}"
            }}
        end)
    end
}}
