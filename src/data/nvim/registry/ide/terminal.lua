return {
  -- Terminal panel. <C-\> toggles it in Normal mode and <C-\><C-\> inside it; Vim's own <C-\><C-n> still leaves terminal mode.
  "akinsho/toggleterm.nvim",
  cmd = { "ToggleTerm" },
  keys = {
    { [[<C-\>]], "<cmd>ToggleTerm direction=horizontal<cr>", desc = "Terminal: toggle panel" },
    { [[<C-\><C-\>]], "<cmd>ToggleTerm direction=horizontal<cr>", mode = "t", desc = "Terminal: toggle panel from terminal mode" },
    { "<leader>tt", "<cmd>ToggleTerm direction=horizontal<cr>", desc = "Terminal: toggle panel" },
    { "<leader>tf", "<cmd>ToggleTerm direction=float<cr>", desc = "Terminal: floating" },
  },
  init = function()
    -- shell::nvim::project::open --terminal open
    if vim.env.SHELL_NVIM_IDE_TERMINAL == "open" then
      vim.api.nvim_create_autocmd("VimEnter", {
        once = true,
        callback = function() vim.schedule(function() vim.cmd("ToggleTerm direction=horizontal") end) end,
      })
    end
  end,
  opts = { size = 15, direction = "horizontal", shade_terminals = false },
}
