-- Entry point. Generated once by shell::nvim::scaffold; edit freely, it is never overwritten.
--
--   lua/core/      options, keymaps, autocmds
--   lua/config/    plugin manager bootstrap and shared setup (lazy.nvim, diagnostics, LSP)
--   lua/plugins/   one lazy.nvim spec file per feature; add your own files here (any name)
--   lua/user/      your own layer: loaded last, never generated again
--   mason-tools.txt  extra Mason packages for `shell::nvim::tools::sync`
vim.g.mapleader = " "
vim.g.maplocalleader = "\\"

require("core.options")
require("core.keymaps")
require("core.autocmds")
require("config.lazy")
require("config.diagnostics")

-- Your layer. A missing lua/user is fine; an error inside it is reported.
local ok, err = pcall(require, "user")
if not ok and not tostring(err):find("module 'user' not found", 1, true) then
    vim.notify("lua/user failed to load:\n" .. tostring(err), vim.log.levels.ERROR)
end
