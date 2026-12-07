-- Bootstraps lazy.nvim and loads every spec in lua/plugins/.
-- The lockfile (lazy-lock.json, next to init.lua) pins plugin commits: commit it, and restore it
-- on another machine with `shell::nvim::plugin::restore`.
local lazypath = vim.fn.stdpath("data") .. "/lazy/lazy.nvim"
if not vim.uv.fs_stat(lazypath) then
    local out = vim.fn.system({"git", "clone", "--filter=blob:none", "--branch=stable",
                               "https://github.com/folke/lazy.nvim.git", lazypath})
    if vim.v.shell_error ~= 0 then
        error("Could not bootstrap lazy.nvim:\n" .. out)
    end
end
vim.opt.rtp:prepend(lazypath)

require("lazy").setup({
    spec = {{
        import = "plugins"
    }},
    lockfile = vim.fn.stdpath("config") .. "/lazy-lock.json",
    install = {
        colorscheme = {"tokyonight", "habamax"}
    },
    checker = {
        enabled = false
    }, -- updates are explicit: shell::nvim::plugin::update
    rocks = {
        enabled = false
    }, -- no luarocks/hererocks needed (keeps :checkhealth lazy free of errors)
    change_detection = {
        notify = false
    },
    performance = {
        rtp = {
            disabled_plugins = {"gzip", "tarPlugin", "tohtml", "tutor", "zipPlugin"}
        }
    }
})
