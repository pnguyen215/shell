-- Fuzzy finder (fzf-lua). Needs the fzf binary; uses ripgrep and fd when present.
return {
    "ibhagwan/fzf-lua",
    cmd = "FzfLua",
    dependencies = {"nvim-tree/nvim-web-devicons"},
    keys = {{
        "<leader>ff",
        "<cmd>FzfLua files<cr>",
        desc = "Find files"
    }, {
        "<leader>fg",
        "<cmd>FzfLua live_grep<cr>",
        desc = "Grep"
    }, {
        "<leader>fb",
        "<cmd>FzfLua buffers<cr>",
        desc = "Buffers"
    }, {
        "<leader>fh",
        "<cmd>FzfLua helptags<cr>",
        desc = "Help"
    }, {
        "<leader>fr",
        "<cmd>FzfLua oldfiles<cr>",
        desc = "Recent files"
    }, {
        "<leader>fd",
        "<cmd>FzfLua diagnostics_document<cr>",
        desc = "Diagnostics"
    }},
    opts = {}
}
