return {
    -- Buffer tabs. <S-h> and <S-l> (core keymaps) already move between them.
    "akinsho/bufferline.nvim",
    event = "VeryLazy",
    dependencies = {"nvim-tree/nvim-web-devicons"},
    keys = {{
        "<leader>bp",
        "<cmd>BufferLineTogglePin<cr>",
        desc = "Buffer: pin"
    }, {
        "<leader>bo",
        "<cmd>BufferLineCloseOthers<cr>",
        desc = "Buffer: close the others"
    }, {
        "<leader>bb",
        "<cmd>BufferLinePick<cr>",
        desc = "Buffer: pick by letter"
    }},
    opts = {
        options = {
            always_show_bufferline = false,
            diagnostics = "nvim_lsp",
            offsets = {{
                filetype = "NvimTree",
                text = "Files",
                text_align = "left"
            }}
        }
    }
}
