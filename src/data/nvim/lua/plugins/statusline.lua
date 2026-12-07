-- Statusline (needs a Nerd Font for the icons; see shell::nvim::env::font).
return {
    "nvim-lualine/lualine.nvim",
    event = "VeryLazy",
    dependencies = {"nvim-tree/nvim-web-devicons"},
    opts = {
        options = {
            theme = "auto",
            globalstatus = true
        }
    }
}
