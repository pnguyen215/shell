return
    { -- Mouse hover and Ctrl+Click / Alt+Click go to definition: no plugin. Its key is the switch: the spec exists only while the feature is on, and starts the shared IDE runtime.
    {
        name = "shell-nav-mouse",
        dir = vim.fn.stdpath("config"),
        lazy = true,
        init = function()
            vim.api.nvim_create_autocmd("VimEnter", {
                once = true,
                callback = function()
                    require("shell_managed.ide_nav").mouse_enable()
                end
            })
        end
    }}
