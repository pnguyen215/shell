return { -- JavaScript and TypeScript: typescript-language-server, prettier, eslint_d, js-debug (DAP).
{
    "nvim-treesitter/nvim-treesitter",
    opts = {
        ensure_installed = {"javascript", "typescript", "jsdoc"}
    }
}, {
    name = "shell-lang-javascript",
    dir = vim.fn.stdpath("config"),
    lazy = true,
    init = function()
        local m = require("shell_managed")
        m.fmt({
            javascript = {"prettier"},
            typescript = {"prettier"}
        })
        m.lint({
            javascript = {"eslint_d"},
            typescript = {"eslint_d"}
        })
        m.ft({"javascript", "typescript"}, {
            shiftwidth = 2,
            tabstop = 2,
            softtabstop = 2,
            expandtab = true
        }, {{"<leader>lj", "<cmd>split | terminal node %<cr>", "Node: run file"}})
        m.dap(function(dap)
            dap.adapters["pwa-node"] = {
                type = "server",
                host = "localhost",
                port = "${port}",
                executable = {
                    command = m.mason_bin("js-debug-adapter"),
                    args = {"${port}"}
                }
            }
            dap.configurations.javascript = dap.configurations.javascript or {{
                type = "pwa-node",
                request = "launch",
                name = "Launch file",
                program = "${file}",
                cwd = "${workspaceFolder}"
            }}
        end)
    end
}}
