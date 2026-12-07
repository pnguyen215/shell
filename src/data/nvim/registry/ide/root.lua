return
    { -- Project root detection, no plugin: the window's directory follows the nearest marker (.git, go.mod ...) of the
    -- current file. The markers come from lua/shell_managed/ide.lua (SHELL_NVIM_IDE_ROOT_MARKERS).
    {
        name = "shell-ide-root",
        dir = vim.fn.stdpath("config"),
        lazy = true,
        init = function()
            local ok, ide = pcall(require, "shell_managed.ide")
            local markers = ok and ide.root_markers or {".git"}
            local function to_root(buf)
                if vim.bo[buf].buftype ~= "" then
                    return
                end
                local name = vim.api.nvim_buf_get_name(buf)
                if name == "" then
                    return
                end
                local root = vim.fs.root(name, markers)
                if root and root ~= vim.fn.getcwd(0) then
                    vim.cmd.lcd(vim.fn.fnameescape(root))
                end
            end
            vim.api.nvim_create_autocmd({"BufEnter", "VimEnter"}, {
                group = vim.api.nvim_create_augroup("shell_ide_root", {
                    clear = true
                }),
                callback = function(args)
                    to_root(args.buf)
                end
            })
            vim.keymap.set("n", "<leader>pr", function()
                to_root(vim.api.nvim_get_current_buf())
            end, {
                desc = "Project: go to the root"
            })
        end
    }}
