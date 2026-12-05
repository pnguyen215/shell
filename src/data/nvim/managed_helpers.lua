-- Helpers for the specs of language, search and AI features (shell::nvim). They are plain functions: nothing runs
-- until a feature that is on calls them from its spec.

-- Add linters to nvim-lint once it is loaded:  M.lint({ python = { "ruff" } })
function M.lint(map)
  local function apply()
    local ok, lint = pcall(require, "lint")
    if not ok then return end
    lint.linters_by_ft = vim.tbl_extend("keep", lint.linters_by_ft or {}, map)
  end
  if package.loaded["lint"] then return apply() end
  vim.api.nvim_create_autocmd("User", {
    pattern = "LazyLoad",
    callback = function(ev)
      if ev.data == "nvim-lint" then apply() end
    end,
  })
end

-- Add formatters to conform.nvim once it is loaded; a filetype that already has formatters keeps them.
function M.fmt(map)
  local function apply()
    local ok, conform = pcall(require, "conform")
    if not ok then return end
    conform.formatters_by_ft = vim.tbl_extend("keep", conform.formatters_by_ft or {}, map)
  end
  if package.loaded["conform"] then return apply() end
  vim.api.nvim_create_autocmd("User", {
    pattern = "LazyLoad",
    callback = function(ev)
      if ev.data == "conform.nvim" then apply() end
    end,
  })
end

-- Run fn(dap) once nvim-dap is loaded (it only is while the debug.dap feature is on).
function M.dap(fn)
  local function apply()
    local ok, dap = pcall(require, "dap")
    if ok then fn(dap) end
  end
  if package.loaded["dap"] then return apply() end
  vim.api.nvim_create_autocmd("User", {
    pattern = "LazyLoad",
    callback = function(ev)
      if ev.data == "nvim-dap" then apply() end
    end,
  })
end

-- Filetype settings and buffer-local keys:  M.ft({ "python" }, { shiftwidth = 4 }, { { "<leader>lp", "<cmd>...<cr>", "Run" } })
function M.ft(fts, opts, maps)
  vim.api.nvim_create_autocmd("FileType", {
    pattern = fts,
    callback = function(ev)
      for name, value in pairs(opts or {}) do vim.opt_local[name] = value end
      for _, m in ipairs(maps or {}) do
        vim.keymap.set("n", m[1], m[2], { buffer = ev.buf, desc = m[3] })
      end
    end,
  })
end

-- Path of an executable that Mason installed.
function M.mason_bin(name)
  return vim.fn.stdpath("data") .. "/mason/bin/" .. name
end

-- Environment-only access to secrets: generated files never contain a key, they read it when needed.
function M.env(name)
  local v = vim.env[name]
  if v == nil or v == "" then return nil end
  return v
end

-- Open or close the quickfix ("c") or location ("l") list.
function M.toggle_list(kind)
  if kind == "l" then
    local open = vim.fn.getloclist(0, { winid = 0 }).winid ~= 0
    local ok = pcall(vim.cmd, open and "lclose" or "lopen")
    if not ok then vim.notify("Location list is empty", vim.log.levels.INFO) end
  else
    local open = vim.fn.getqflist({ winid = 0 }).winid ~= 0
    vim.cmd(open and "cclose" or "copen")
  end
end
