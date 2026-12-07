return
    { -- Hover documentation on K: no plugin. Its key is the switch: the spec exists only while the feature is on, and starts the shared IDE runtime.
    {
        name = "shell-nav-hover",
        dir = vim.fn.stdpath("config"),
        lazy = true,
        init = function()
            require("shell_managed.ide_keymaps").setup()
            require("shell_managed.ide_nav").hover_enable()
        end
    }}
