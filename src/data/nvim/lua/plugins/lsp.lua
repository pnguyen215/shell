-- Language servers: nvim-lspconfig supplies the server definitions, mason-lspconfig enables every server
-- that Mason has installed (see lua/config/lsp.lua and shell::nvim::tools::sync).
return {{
    "neovim/nvim-lspconfig",
    event = {"BufReadPre", "BufNewFile"},
    dependencies = {"mason-org/mason.nvim", {
        "mason-org/mason-lspconfig.nvim",
        opts = {
            automatic_enable = true
        }
    }},
    config = function()
        require("config.lsp")
    end
}}
