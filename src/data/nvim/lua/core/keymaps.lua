-- Core keymaps. Plugin keymaps live next to their plugin in lua/plugins/.
local map = vim.keymap.set

map("n", "<Esc>", "<cmd>nohlsearch<cr>", {
    desc = "Clear search highlight"
})
map("n", "<leader>w", "<cmd>write<cr>", {
    desc = "Save"
})
map("n", "<leader>q", "<cmd>quit<cr>", {
    desc = "Quit window"
})

-- Windows and buffers
map("n", "<C-h>", "<C-w>h", {
    desc = "Window left"
})
map("n", "<C-j>", "<C-w>j", {
    desc = "Window down"
})
map("n", "<C-k>", "<C-w>k", {
    desc = "Window up"
})
map("n", "<C-l>", "<C-w>l", {
    desc = "Window right"
})
map("n", "<S-h>", "<cmd>bprevious<cr>", {
    desc = "Previous buffer"
})
map("n", "<S-l>", "<cmd>bnext<cr>", {
    desc = "Next buffer"
})
map("n", "<leader>bd", "<cmd>bdelete<cr>", {
    desc = "Delete buffer"
})

-- Move lines in visual mode, keep the selection when indenting
map("v", "J", ":m '>+1<cr>gv=gv", {
    desc = "Move selection down"
})
map("v", "K", ":m '<-2<cr>gv=gv", {
    desc = "Move selection up"
})
map("v", "<", "<gv")
map("v", ">", ">gv")

-- Diagnostics
map("n", "[d", function()
    vim.diagnostic.jump({
        count = -1,
        float = true
    })
end, {
    desc = "Previous diagnostic"
})
map("n", "]d", function()
    vim.diagnostic.jump({
        count = 1,
        float = true
    })
end, {
    desc = "Next diagnostic"
})
map("n", "<leader>e", vim.diagnostic.open_float, {
    desc = "Line diagnostics"
})
