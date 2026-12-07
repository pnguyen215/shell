-- Linting (nvim-lint). A linter whose executable is missing is skipped.
return {
    "mfussenegger/nvim-lint",
    event = {"BufReadPost", "BufNewFile", "BufWritePost"},
    config = function()
        local lint = require("lint")
        lint.linters_by_ft = {
            sh = {"shellcheck"},
            bash = {"shellcheck"},
            python = {"ruff"},
            go = {"golangcilint"},
            javascript = {"eslint_d"},
            typescript = {"eslint_d"},
            markdown = {"markdownlint"},
            yaml = {"yamllint"},
            dockerfile = {"hadolint"}
        }
        vim.api.nvim_create_autocmd({"BufReadPost", "BufWritePost", "InsertLeave"}, {
            group = vim.api.nvim_create_augroup("user_lint", {
                clear = true
            }),
            callback = function()
                local names = lint.linters_by_ft[vim.bo.filetype] or {}
                for _, name in ipairs(names) do
                    local linter = lint.linters[name]
                    local cmd = linter and linter.cmd
                    if type(cmd) == "function" then
                        cmd = cmd()
                    end
                    if cmd and vim.fn.executable(cmd) == 1 then
                        lint.try_lint(name)
                    end
                end
            end
        })
    end
}
