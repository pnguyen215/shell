return
    { -- Extra search keys on fzf-lua (the starter picker keeps <leader>f*). Needs the fzf binary and ripgrep; fd speeds up files.
    {
        "ibhagwan/fzf-lua",
        cmd = "FzfLua",
        keys = {{
            "<leader>sg",
            "<cmd>FzfLua grep_cword<cr>",
            desc = "Search: word under cursor"
        }, {
            "<leader>sf",
            "<cmd>FzfLua files<cr>",
            desc = "Search: files"
        }, {
            "<leader>s/",
            "<cmd>FzfLua blines<cr>",
            desc = "Search: in this buffer"
        }, {
            "<leader>sk",
            "<cmd>FzfLua keymaps<cr>",
            desc = "Search: keymaps"
        }, {
            "<leader>s.",
            "<cmd>FzfLua resume<cr>",
            desc = "Search: resume last"
        }}
    }}
