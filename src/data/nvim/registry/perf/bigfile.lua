return
    { -- Large-file protection, no plugin: above perf.bigfile_mb or with a very long line a buffer opens with syntax, treesitter,
    -- the language server, hover and git signs off, and a message says why. Limits: shell::nvim::ide::limits.
    {
        name = "shell-perf-bigfile",
        dir = vim.fn.stdpath("config"),
        lazy = true,
        init = function()
            require("shell_managed.ide_perf").bigfile_enable()
        end
    }}
