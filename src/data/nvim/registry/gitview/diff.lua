return {
    -- Diff of a file against HEAD or a revision (diffview.nvim); commit details come from the library's diff browser.
    "sindrets/diffview.nvim",
    cmd = {"DiffviewOpen", "DiffviewClose", "DiffviewFileHistory", "DiffviewToggleFiles"},
    init = function()
        require("shell_managed.ide_keymaps").setup()
    end,
    opts = {}
}
