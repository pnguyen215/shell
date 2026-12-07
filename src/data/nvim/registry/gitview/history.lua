return
    { -- Git history views (library fzf viewers in a floating terminal): no plugin of its own. Its key is the switch: the spec exists only while the feature is on, and starts the shared
    -- IDE runtime, which maps the keys of the keymap profile in effect.
    {
        name = "shell-gitview-history",
        dir = vim.fn.stdpath("config"),
        lazy = true,
        init = function()
            require("shell_managed.ide_keymaps").setup()
        end
    }}
