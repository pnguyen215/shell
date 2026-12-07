return {
    -- Diagnostics panel (trouble). Quickfix and location list keys belong to the search presets (<leader>xq, xl, xd).
    "folke/trouble.nvim",
    cmd = {"Trouble"},
    keys = {{
        "<leader>xx",
        "<cmd>Trouble diagnostics toggle<cr>",
        desc = "Diagnostics panel: workspace"
    }, {
        "<leader>xX",
        "<cmd>Trouble diagnostics toggle filter.buf=0<cr>",
        desc = "Diagnostics panel: this buffer"
    }},
    opts = {}
}
