return
    { -- Call hierarchy keys (incoming, outgoing, references list) of the keymap profile: no plugin. Its key is the switch: the spec exists only while the feature is on, and starts the shared IDE runtime.
    {
        name = "shell-nav-calls",
        dir = vim.fn.stdpath("config"),
        lazy = true,
        init = function()
            require("shell_managed.ide_keymaps").setup()
        end
    }}
