return
    { -- Jump anywhere on screen in a few keystrokes: s (jump), S (tree-sitter select), Ctrl-s toggles it inside / search.
    {
        "folke/flash.nvim",
        event = "VeryLazy",
        opts = {},
        keys = {{
            "s",
            mode = {"n", "x", "o"},
            function()
                require("flash").jump()
            end,
            desc = "Flash: jump"
        }, {
            "S",
            mode = {"n", "x", "o"},
            function()
                require("flash").treesitter()
            end,
            desc = "Flash: tree-sitter select"
        }, {
            "<c-s>",
            mode = {"c"},
            function()
                require("flash").toggle()
            end,
            desc = "Flash: toggle in search"
        }}
    }}
