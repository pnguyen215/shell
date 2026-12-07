return { -- C and C++: clangd (LSP), clang-format, codelldb (DAP), 4-space indent.
{
    "nvim-treesitter/nvim-treesitter",
    opts = {
        ensure_installed = {"c", "cpp", "cmake", "make"}
    }
}, {
    name = "shell-lang-c",
    dir = vim.fn.stdpath("config"),
    lazy = true,
    init = function()
        local m = require("shell_managed")
        m.fmt({
            c = {"clang-format"},
            cpp = {"clang-format"}
        })
        m.ft({"c", "cpp"}, {
            shiftwidth = 4,
            tabstop = 4,
            softtabstop = 4,
            expandtab = true,
            colorcolumn = "100"
        }, {{"<leader>lc", "<cmd>LspClangdSwitchSourceHeader<cr>", "C/C++: switch source/header"}})
        m.dap(function(dap)
            dap.adapters.codelldb = {
                type = "server",
                port = "${port}",
                executable = {
                    command = m.mason_bin("codelldb"),
                    args = {"--port", "${port}"}
                }
            }
            dap.configurations.c = dap.configurations.c or {{
                name = "Launch executable",
                type = "codelldb",
                request = "launch",
                cwd = "${workspaceFolder}",
                program = function()
                    return vim.fn.input("Executable: ", vim.fn.getcwd() .. "/", "file")
                end
            }}
            dap.configurations.cpp = dap.configurations.cpp or dap.configurations.c
        end)
    end
}}
