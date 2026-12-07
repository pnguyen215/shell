return
    { -- Extra search keys on Telescope (the starter picker keeps <leader>f*). Needs ripgrep; fd speeds up file search.
    {
        "nvim-telescope/telescope.nvim",
        cmd = "Telescope",
        dependencies = {"nvim-lua/plenary.nvim"},
        keys = {{
            "<leader>sg",
            "<cmd>Telescope grep_string<cr>",
            desc = "Search: word under cursor"
        }, {
            "<leader>sf",
            "<cmd>Telescope find_files hidden=true<cr>",
            desc = "Search: files (with hidden)"
        }, {
            "<leader>s/",
            "<cmd>Telescope current_buffer_fuzzy_find<cr>",
            desc = "Search: in this buffer"
        }, {
            "<leader>sk",
            "<cmd>Telescope keymaps<cr>",
            desc = "Search: keymaps"
        }, {
            "<leader>s.",
            "<cmd>Telescope resume<cr>",
            desc = "Search: resume last"
        }}
    }}
