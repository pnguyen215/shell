-- Shows the available keymaps after a pause.
return {
    "folke/which-key.nvim",
    event = "VeryLazy",
    opts = {
        spec = {{
            "<leader>f",
            group = "find"
        }, {
            "<leader>g",
            group = "git"
        }, {
            "<leader>c",
            group = "code"
        }, {
            "<leader>b",
            group = "buffer"
        }, {
            "<leader>d",
            group = "debug"
        }}
    },
    keys = {{
        "<leader>?",
        function()
            require("which-key").show({
                global = false
            })
        end,
        desc = "Buffer keymaps"
    }}
}
