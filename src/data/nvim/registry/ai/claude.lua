return
    { -- Claude Code in a terminal split. No plugin: the claude program is run directly (see lua/shell_managed/init.lua).
    {
        name = "shell-ai-claude",
        dir = vim.fn.stdpath("config"),
        lazy = true,
        init = function()
            require("shell_managed").ai({
                name = "claude",
                label = "Claude",
                bin = "claude",
                env = "ANTHROPIC_API_KEY",
                prefix = "<leader>ac"
            })
        end
    }}
