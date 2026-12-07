return
    { -- Navigation keys (type definition, implementation, signature help) of the keymap profile: no plugin. Its key is the switch: the spec exists only while the feature is on, and starts the shared IDE runtime.
    {
        name = "shell-nav-goto",
        dir = vim.fn.stdpath("config"),
        lazy = true,
        init = function()
            require("shell_managed.ide_keymaps").setup()
        end
    }}
