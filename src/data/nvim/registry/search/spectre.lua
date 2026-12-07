return { -- Project-wide search and replace with a preview list (needs ripgrep; replacing uses sed).
{
    "nvim-pack/nvim-spectre",
    cmd = "Spectre",
    dependencies = {"nvim-lua/plenary.nvim"},
    opts = {
        open_cmd = "vnew"
    },
    keys = {{
        "<leader>sR",
        function()
            require("spectre").toggle()
        end,
        desc = "Replace in project"
    }, {
        "<leader>sW",
        function()
            require("spectre").open_visual({
                select_word = true
            })
        end,
        desc = "Replace word in project"
    }}
}}
