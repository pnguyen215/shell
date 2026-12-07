-- Syntax highlighting, indentation and text objects from tree-sitter grammars (compiled with cc/make).
return {
    "nvim-treesitter/nvim-treesitter",
    branch = "master",
    build = ":TSUpdate",
    event = {"BufReadPost", "BufNewFile"},
    cmd = {"TSInstall", "TSUpdate", "TSInstallInfo"},
    main = "nvim-treesitter.configs",
    opts = {
        ensure_installed = {"bash", "c", "diff", "html", "javascript", "json", "lua", "luadoc", "markdown",
                            "markdown_inline", "python", "query", "vim", "vimdoc", "yaml"},
        auto_install = false,
        highlight = {
            enable = true
        },
        indent = {
            enable = true
        }
    }
}
