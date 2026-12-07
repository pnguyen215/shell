-- Fuzzy finder (Telescope). Uses ripgrep for text search and fd for files.
return {
    "nvim-telescope/telescope.nvim",
    cmd = "Telescope",
    dependencies = {"nvim-lua/plenary.nvim", {
        "nvim-telescope/telescope-fzf-native.nvim",
        build = "make",
        cond = function()
            return vim.fn.executable("make") == 1
        end
    }},
    keys = {{
        "<leader>ff",
        "<cmd>Telescope find_files<cr>",
        desc = "Find files"
    }, {
        "<leader>fg",
        "<cmd>Telescope live_grep<cr>",
        desc = "Grep"
    }, {
        "<leader>fb",
        "<cmd>Telescope buffers<cr>",
        desc = "Buffers"
    }, {
        "<leader>fh",
        "<cmd>Telescope help_tags<cr>",
        desc = "Help"
    }, {
        "<leader>fr",
        "<cmd>Telescope oldfiles<cr>",
        desc = "Recent files"
    }, {
        "<leader>fd",
        "<cmd>Telescope diagnostics<cr>",
        desc = "Diagnostics"
    }},
    config = function()
        local telescope = require("telescope")
        telescope.setup({})
        pcall(telescope.load_extension, "fzf")
    end
}
