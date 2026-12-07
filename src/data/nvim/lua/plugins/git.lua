-- Git: signs and hunk actions in the buffer, and lazygit in a floating window (when installed).
return {{
    "lewis6991/gitsigns.nvim",
    event = {"BufReadPre", "BufNewFile"},
    opts = {
        on_attach = function(bufnr)
            local gs = require("gitsigns")
            local function map(keys, fn, desc)
                vim.keymap.set("n", keys, fn, {
                    buffer = bufnr,
                    desc = "Git: " .. desc
                })
            end
            map("]h", function()
                gs.nav_hunk("next")
            end, "Next hunk")
            map("[h", function()
                gs.nav_hunk("prev")
            end, "Previous hunk")
            map("<leader>gs", gs.stage_hunk, "Stage hunk")
            map("<leader>gr", gs.reset_hunk, "Reset hunk")
            map("<leader>gp", gs.preview_hunk, "Preview hunk")
            map("<leader>gb", gs.blame_line, "Blame line")
        end
    }
}, {
    "kdheepak/lazygit.nvim",
    cmd = {"LazyGit", "LazyGitCurrentFile"},
    cond = function()
        return vim.fn.executable("lazygit") == 1
    end,
    dependencies = {"nvim-lua/plenary.nvim"},
    keys = {{
        "<leader>gg",
        "<cmd>LazyGit<cr>",
        desc = "Git: lazygit"
    }}
}}
