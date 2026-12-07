return { -- Go: gopls (LSP), goimports + gofumpt (format), golangci-lint, delve (DAP), tabs.
{
    "nvim-treesitter/nvim-treesitter",
    opts = {
        ensure_installed = {"go", "gomod", "gosum", "gowork"}
    }
}, {
    name = "shell-lang-go",
    dir = vim.fn.stdpath("config"),
    lazy = true,
    init = function()
        local m = require("shell_managed")
        m.fmt({
            go = {"goimports", "gofumpt"}
        })
        m.lint({
            go = {"golangcilint"}
        })
        m.ft({"go", "gomod"}, {
            shiftwidth = 4,
            tabstop = 4,
            softtabstop = 4,
            expandtab = false
        }, {{"<leader>lg", "<cmd>split | terminal go test ./...<cr>", "Go: test all packages"}})
        m.dap(function(dap)
            dap.adapters.delve = {
                type = "server",
                port = "${port}",
                executable = {
                    command = "dlv",
                    args = {"dap", "-l", "127.0.0.1:${port}"}
                }
            }
            dap.configurations.go = dap.configurations.go or {{
                type = "delve",
                name = "Debug package",
                request = "launch",
                program = "${fileDirname}"
            }}
        end)
    end
}}
