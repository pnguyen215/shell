-- Editor options. Minimal, widely accepted defaults.
local opt = vim.opt

opt.number = true
opt.relativenumber = true
opt.signcolumn = "yes"
opt.cursorline = true
opt.scrolloff = 8
opt.wrap = false
opt.termguicolors = true
opt.showmode = false -- the statusline shows the mode

opt.expandtab = true
opt.shiftwidth = 2
opt.tabstop = 2
opt.smartindent = true

opt.ignorecase = true
opt.smartcase = true
opt.hlsearch = true
opt.incsearch = true

opt.splitright = true
opt.splitbelow = true

opt.undofile = true
opt.swapfile = false
opt.updatetime = 250
opt.timeoutlen = 400

opt.mouse = "a"
opt.clipboard = "unnamedplus" -- needs a clipboard provider (see shell::nvim::env::check)
opt.completeopt = {"menu", "menuone", "noselect"}
opt.list = true
opt.listchars = {
    tab = "» ",
    trail = "·",
    nbsp = "␣"
}
opt.confirm = true
