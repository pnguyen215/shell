return { -- Quickfix and location-list helpers: toggle, step through, better preview (nvim-bqf).
{
    "kevinhwang91/nvim-bqf",
    ft = "qf",
    opts = {},
    keys = {{
        "<leader>xq",
        function()
            require("shell_managed").toggle_list("c")
        end,
        desc = "Quickfix: toggle list"
    }, {
        "<leader>xl",
        function()
            require("shell_managed").toggle_list("l")
        end,
        desc = "Location list: toggle"
    }, {
        "]q",
        "<cmd>cnext<cr>",
        desc = "Quickfix: next"
    }, {
        "[q",
        "<cmd>cprevious<cr>",
        desc = "Quickfix: previous"
    }, {
        "<leader>xd",
        function()
            vim.diagnostic.setqflist()
        end,
        desc = "Quickfix: all diagnostics"
    }}
}}
