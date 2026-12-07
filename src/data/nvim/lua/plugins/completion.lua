-- Completion (blink.cmp): LSP, path, snippets and buffer sources. A prebuilt binary is downloaded for the pinned version.
return {
    "saghen/blink.cmp",
    version = "1.*",
    event = "InsertEnter",
    dependencies = {"rafamadriz/friendly-snippets"},
    opts = {
        keymap = {
            preset = "default"
        },
        completion = {
            documentation = {
                auto_show = true,
                auto_show_delay_ms = 300
            }
        },
        sources = {
            default = {"lsp", "path", "snippets", "buffer"}
        }
    }
}
