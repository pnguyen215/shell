-- Helpers for the specs of language, search and AI features (shell::nvim). They are plain functions: nothing runs
-- until a feature that is on calls them from its spec.
-- Add linters to nvim-lint once it is loaded:  M.lint({ python = { "ruff" } })
function M.lint(map)
    local function apply()
        local ok, lint = pcall(require, "lint")
        if not ok then
            return
        end
        lint.linters_by_ft = vim.tbl_extend("keep", lint.linters_by_ft or {}, map)
    end
    if package.loaded["lint"] then
        return apply()
    end
    vim.api.nvim_create_autocmd("User", {
        pattern = "LazyLoad",
        callback = function(ev)
            if ev.data == "nvim-lint" then
                apply()
            end
        end
    })
end

-- Add formatters to conform.nvim once it is loaded; a filetype that already has formatters keeps them.
function M.fmt(map)
    local function apply()
        local ok, conform = pcall(require, "conform")
        if not ok then
            return
        end
        conform.formatters_by_ft = vim.tbl_extend("keep", conform.formatters_by_ft or {}, map)
    end
    if package.loaded["conform"] then
        return apply()
    end
    vim.api.nvim_create_autocmd("User", {
        pattern = "LazyLoad",
        callback = function(ev)
            if ev.data == "conform.nvim" then
                apply()
            end
        end
    })
end

-- Run fn(dap) once nvim-dap is loaded (it only is while the debug.dap feature is on).
function M.dap(fn)
    local function apply()
        local ok, dap = pcall(require, "dap")
        if ok then
            fn(dap)
        end
    end
    if package.loaded["dap"] then
        return apply()
    end
    vim.api.nvim_create_autocmd("User", {
        pattern = "LazyLoad",
        callback = function(ev)
            if ev.data == "nvim-dap" then
                apply()
            end
        end
    })
end

-- Filetype settings and buffer-local keys:  M.ft({ "python" }, { shiftwidth = 4 }, { { "<leader>lp", "<cmd>...<cr>", "Run" } })
function M.ft(fts, opts, maps)
    vim.api.nvim_create_autocmd("FileType", {
        pattern = fts,
        callback = function(ev)
            for name, value in pairs(opts or {}) do
                vim.opt_local[name] = value
            end
            for _, m in ipairs(maps or {}) do
                vim.keymap.set("n", m[1], m[2], {
                    buffer = ev.buf,
                    desc = m[3]
                })
            end
        end
    })
end

-- Path of an executable that Mason installed.
function M.mason_bin(name)
    return vim.fn.stdpath("data") .. "/mason/bin/" .. name
end

-- Environment-only access to secrets: generated files never contain a key, they read it when needed.
function M.env(name)
    local v = vim.env[name]
    if v == nil or v == "" then
        return nil
    end
    return v
end

-- Open or close the quickfix ("c") or location ("l") list.
function M.toggle_list(kind)
    if kind == "l" then
        local open = vim.fn.getloclist(0, {
            winid = 0
        }).winid ~= 0
        local ok = pcall(vim.cmd, open and "lclose" or "lopen")
        if not ok then
            vim.notify("Location list is empty", vim.log.levels.INFO)
        end
    else
        local open = vim.fn.getqflist({
            winid = 0
        }).winid ~= 0
        vim.cmd(open and "cclose" or "copen")
    end
end

-- ---------------------------------------------------------------------------------------------------------------
-- AI helpers. The AI tools run as their own command line programs in a terminal split; nothing here stores a key.
-- Settings (provider, model) come from the generated shell_managed/ai.lua; keys come from the environment or, failing
-- that, from the toolkit's key store, and only reach the process that is started.
-- ---------------------------------------------------------------------------------------------------------------
local function ai_conf()
    local ok, conf = pcall(require, "shell_managed.ai")
    return ok and type(conf) == "table" and conf or {}
end

-- A secret by name: the environment first, then the key store file (base64 entries NAME=value), read at run time.
function M.secret(name)
    local v = M.env(name)
    if v then
        return v
    end
    local file = ai_conf().key_file
    if not file then
        return nil
    end
    local f = io.open(file, "r")
    if not f then
        return nil
    end
    local found
    for line in f:lines() do
        local k, val = line:match("^([^=#%s]+)=(.*)$")
        if k == name then
            local ok, decoded = pcall(vim.base64.decode, val)
            if ok then
                found = decoded
            end
            break
        end
    end
    f:close()
    return found
end

local ai_terms = {}

local function ai_command(p)
    local conf = ai_conf()[p.name] or {}
    local cmd = {p.bin}
    if p.name == "opencode" then
        if conf.model and conf.model ~= "" then
            local model = conf.provider and conf.provider ~= "" and (conf.provider .. "/" .. conf.model) or conf.model
            vim.list_extend(cmd, {"--model", model})
        end
    elseif conf.model and conf.model ~= "" then
        vim.list_extend(cmd, {"--model", conf.model})
    end
    return cmd
end

local function ai_env(p)
    local env = {}
    local names = {p.env}
    local conf = ai_conf()[p.name] or {}
    if conf.env then
        names = {conf.env}
    end
    for _, name in ipairs(names) do
        local v = name and M.secret(name)
        if v then
            env[name] = v
        end
    end
    return env
end

-- Open (or focus) the provider's terminal split. Returns the state table, or nil when the program is missing.
function M.ai_open(p)
    local st = ai_terms[p.name]
    if st and st.win and vim.api.nvim_win_is_valid(st.win) then
        vim.api.nvim_set_current_win(st.win)
        return st
    end
    if st and st.buf and vim.api.nvim_buf_is_valid(st.buf) then
        vim.cmd("botright vsplit")
        vim.api.nvim_win_set_buf(0, st.buf)
        st.win = vim.api.nvim_get_current_win()
        return st
    end
    if vim.fn.executable(p.bin) ~= 1 then
        vim.notify(p.label .. ": '" .. p.bin .. "' is not installed (shell::nvim::ai::status explains)",
            vim.log.levels.ERROR)
        return nil
    end
    vim.cmd("botright vsplit | enew")
    local job
    local opts = {
        env = ai_env(p)
    }
    if vim.fn.has("nvim-0.11") == 1 then
        opts.term = true
        job = vim.fn.jobstart(ai_command(p), opts)
    else
        job = vim.fn.termopen(ai_command(p), opts)
    end
    vim.bo.bufhidden = "hide"
    st = {
        buf = vim.api.nvim_get_current_buf(),
        win = vim.api.nvim_get_current_win(),
        job = job,
        fresh = true
    }
    ai_terms[p.name] = st
    vim.cmd("startinsert")
    return st
end

-- Show the split, or hide it while the program keeps running.
function M.ai_toggle(p)
    local st = ai_terms[p.name]
    if st and st.win and vim.api.nvim_win_is_valid(st.win) then
        vim.api.nvim_win_close(st.win, false)
        st.win = nil
        return
    end
    M.ai_open(p)
end

-- Paste text into the tool's prompt (bracketed paste, so line breaks do not submit) and press Enter.
local function ai_send(p, text)
    local st = M.ai_open(p)
    if not st or not st.job or st.job <= 0 then
        return
    end
    local delay = st.fresh and 1200 or 0
    st.fresh = false
    vim.defer_fn(function()
        pcall(vim.api.nvim_chan_send, st.job, "\27[200~" .. text .. "\27[201~\r")
    end, delay)
end

-- Where the cursor (or the visual selection) is: "path:first-last" and the selected text, if any.
local function ai_context(visual)
    local path = vim.fn.expand("%:.")
    if path == "" then
        return "the current buffer", nil
    end
    if not visual then
        return path, nil
    end
    local a, b = vim.fn.line("v"), vim.fn.line(".")
    if a > b then
        a, b = b, a
    end
    local lines = vim.api.nvim_buf_get_lines(0, a - 1, b, false)
    return string.format("%s lines %d-%d", path, a, b), table.concat(lines, "\n")
end

-- What each keymap asks for. `ask` and `edit` prompt for the question or the instruction first.
local ai_prompts = {
    explain = "Explain what this code does and why:",
    refactor = "Suggest a refactor that keeps the behaviour and makes this code simpler to read:",
    ask = "",
    edit = ""
}

function M.ai_prompt(p, kind, visual)
    local where, selection = ai_context(visual)
    local function go(extra)
        local head = ai_prompts[kind]
        if extra and extra ~= "" then
            head = (head ~= "" and (head .. " ") or "") .. extra
        end
        local text = head .. "\n\nIn " .. where .. (selection and (":\n" .. selection) or ".")
        ai_send(p, text)
    end
    if kind == "ask" or kind == "edit" then
        vim.ui.input({
            prompt = p.label .. (kind == "edit" and " edit: " or " ask: ")
        }, function(input)
            if input and input ~= "" then
                go(kind == "edit" and ("Make this change: " .. input) or input)
            end
        end)
    else
        go()
    end
end

-- Register the keymaps of a provider: <prefix>c toggle, a ask, e explain, r refactor, d edit.
function M.ai(p)
    local map = vim.keymap.set
    map("n", p.prefix .. "c", function()
        M.ai_toggle(p)
    end, {
        desc = p.label .. ": toggle terminal"
    })
    for _, k in ipairs({{"a", "ask", "ask"}, {"e", "explain", "explain"}, {"r", "refactor", "refactor"},
                        {"d", "edit", "edit"}}) do
        map("n", p.prefix .. k[1], function()
            M.ai_prompt(p, k[2], false)
        end, {
            desc = p.label .. ": " .. k[3]
        })
        map("v", p.prefix .. k[1], function()
            M.ai_prompt(p, k[2], true)
        end, {
            desc = p.label .. ": " .. k[3] .. " selection"
        })
    end
end
