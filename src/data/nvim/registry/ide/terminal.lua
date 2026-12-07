-- Terminal panel. <C-\> toggles it in Normal mode and <C-\><C-\> inside it. Ways back to Normal mode from a terminal, whatever the
-- keymap profile: Vim's own <C-\><C-n>, and <Esc><Esc> (a lone <Esc> goes to the shell, so vi-mode and readline keep it).
-- If the toggle plugin is missing or fails, the built-in :terminal is opened instead and the reason is shown.
local function toggle(direction)
    local ok, err = pcall(vim.cmd, "ToggleTerm direction=" .. direction)
    if ok then
        return
    end
    vim.notify(("Terminal plugin (toggleterm) is not available, using the built-in :terminal: %s"):format(
        (tostring(err):gsub("\n.*", ""))), vim.log.levels.WARN)
    if vim.bo.buftype == "terminal" then
        vim.cmd("hide")
    else
        vim.cmd(direction == "float" and "tab terminal" or "botright 15split | terminal")
    end
end

return {
    "akinsho/toggleterm.nvim",
    cmd = {"ToggleTerm"},
    keys = {{
        [[<C-\>]],
        function()
            toggle("horizontal")
        end,
        desc = "Terminal: toggle panel"
    }, {
        [[<C-\><C-\>]],
        function()
            toggle("horizontal")
        end,
        mode = "t",
        desc = "Terminal: toggle panel from terminal mode"
    }, {
        "<leader>tt",
        function()
            toggle("horizontal")
        end,
        desc = "Terminal: toggle panel"
    }, {
        "<leader>tf",
        function()
            toggle("float")
        end,
        desc = "Terminal: floating"
    }},
    init = function()
        -- every terminal buffer (the panel, :terminal, the AI split): <Esc><Esc> returns to Normal mode
        vim.api.nvim_create_autocmd("TermOpen", {
            group = vim.api.nvim_create_augroup("shell_terminal_escape", {
                clear = true
            }),
            callback = function(ev)
                vim.keymap.set("t", "<Esc><Esc>", [[<C-\><C-n>]], {
                    buffer = ev.buf,
                    desc = "Terminal: back to Normal mode"
                })
            end
        })
        -- shell::nvim::project::open --terminal open
        if vim.env.SHELL_NVIM_IDE_TERMINAL == "open" then
            vim.api.nvim_create_autocmd("VimEnter", {
                once = true,
                callback = function()
                    vim.schedule(function()
                        toggle("horizontal")
                    end)
                end
            })
        end
    end,
    opts = {
        size = 15,
        direction = "horizontal",
        shade_terminals = false
    }
}
