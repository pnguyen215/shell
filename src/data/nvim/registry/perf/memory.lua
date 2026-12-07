return
    { -- Memory limits, no plugin: caps on terminals and hidden buffers, idle buffers and language servers released (they restart on
    -- demand), bounded undo and sessions, file watchers and search kept off node_modules, .git, vendor and build folders.
    -- Started after the first frame (VeryLazy). Limits: shell::nvim::ide::limits.
    {
        name = "shell-perf-memory",
        dir = vim.fn.stdpath("config"),
        lazy = true,
        init = function()
            vim.api.nvim_create_autocmd("User", {
                pattern = "VeryLazy",
                once = true,
                callback = function()
                    require("shell_managed.ide_perf").memory_enable()
                end
            })
        end
    }}
