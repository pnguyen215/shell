return {
    -- Session restore. Sessions are saved on exit, one per directory, under the folder in lua/shell_managed/ide.lua
    -- (inside ~/.shell-config, so they are part of a backup). `shell::nvim::project::open` restores one at start.
    "folke/persistence.nvim",
    event = "BufReadPre",
    keys = {{
        "<leader>Ss",
        function()
            require("persistence").load()
        end,
        desc = "Session: restore for this directory"
    }, {
        "<leader>Sl",
        function()
            require("persistence").load({
                last = true
            })
        end,
        desc = "Session: restore the last one"
    }, {
        "<leader>Sd",
        function()
            require("persistence").stop()
        end,
        desc = "Session: do not save on exit"
    }},
    init = function()
        local mode = vim.env.SHELL_NVIM_IDE_SESSION
        if (mode == "restore" or mode == "last") and vim.fn.argc() == 0 then
            vim.api.nvim_create_autocmd("VimEnter", {
                once = true,
                nested = true,
                callback = function()
                    require("persistence").load({
                        last = mode == "last"
                    })
                end
            })
        end
    end,
    opts = function()
        local ok, ide = pcall(require, "shell_managed.ide")
        return {
            dir = (ok and ide.session_dir or vim.fn.stdpath("state") .. "/sessions") .. "/"
        }
    end
}
