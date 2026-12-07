return
    { -- OpenCode in a terminal split. No plugin: the opencode program is run directly (see lua/shell_managed/init.lua).
    {
        name = "shell-ai-opencode",
        dir = vim.fn.stdpath("config"),
        lazy = true,
        init = function()
            require("shell_managed").ai({
                name = "opencode",
                label = "OpenCode",
                bin = "opencode",
                prefix = "<leader>ao"
            })
        end
    }}
