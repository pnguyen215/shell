return {
    -- File tree. Loaded on its keys or command, so it costs nothing at startup unless the project is opened with the tree.
    "nvim-tree/nvim-tree.lua",
    cmd = {"NvimTreeToggle", "NvimTreeFindFile", "NvimTreeOpen"},
    keys = {{
        "<leader>E",
        "<cmd>NvimTreeToggle<cr>",
        desc = "Tree: toggle"
    }, {
        "<leader>o",
        "<cmd>NvimTreeFindFile<cr>",
        desc = "Tree: reveal current file"
    }},
    dependencies = {"nvim-tree/nvim-web-devicons"},
    init = function()
        -- shell::nvim::project::open --tree open
        if vim.env.SHELL_NVIM_IDE_TREE == "open" then
            vim.api.nvim_create_autocmd("VimEnter", {
                once = true,
                callback = function()
                    vim.schedule(function()
                        vim.cmd("NvimTreeOpen")
                    end)
                end
            })
        end
    end,
    opts = {
        sync_root_with_cwd = true,
        respect_buf_cwd = true,
        view = {
            width = 32
        },
        renderer = {
            group_empty = true
        },
        filters = {
            dotfiles = false
        }
    }
}
