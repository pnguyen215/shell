return { -- Project-wide search and replace in a buffer you can edit (needs ripgrep).
{
    "MagicDuck/grug-far.nvim",
    cmd = "GrugFar",
    opts = {
        headerMaxWidth = 80
    },
    keys = {{
        "<leader>sR",
        function()
            require("grug-far").open()
        end,
        mode = {"n", "v"},
        desc = "Replace in project"
    }, {
        "<leader>sW",
        function()
            require("grug-far").open({
                prefills = {
                    search = vim.fn.expand("<cword>")
                }
            })
        end,
        desc = "Replace word in project"
    }}
}}
