-- Formatting (conform.nvim). A formatter runs only when its executable exists (install them with
-- `shell::nvim::tools::sync`); otherwise the language server formats.
return {
    "stevearc/conform.nvim",
    event = "BufWritePre",
    cmd = "ConformInfo",
    keys = {{
        "<leader>cf",
        function()
            require("conform").format({
                async = true,
                lsp_format = "fallback"
            })
        end,
        desc = "Format buffer"
    }},
    opts = {
        formatters_by_ft = {
            lua = {"stylua"},
            sh = {"shfmt"},
            bash = {"shfmt"},
            python = {"ruff_format"},
            go = {"goimports", "gofumpt"},
            javascript = {"prettier"},
            typescript = {"prettier"},
            json = {"prettier"},
            yaml = {"prettier"},
            markdown = {"prettier"},
            html = {"prettier"},
            css = {"prettier"},
            java = {"google-java-format"},
            c = {"clang-format"},
            cpp = {"clang-format"}
        },
        format_on_save = {
            timeout_ms = 1500,
            lsp_format = "fallback"
        }
    }
}
