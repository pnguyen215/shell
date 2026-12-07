-- Headless installer used by shell::nvim::tools::sync (read by the library, not part of a config).
-- Reads the packages from $SHELL_NVIM_MASON_PACKAGES (space separated), installs those that are missing,
-- waits for all of them and exits non-zero when any fails. Output: one `ok`/`FAIL` line per package.
local wait_ms = tonumber(vim.env.SHELL_NVIM_MASON_WAIT_MS) or 900000
local names = vim.split(vim.env.SHELL_NVIM_MASON_PACKAGES or "", "%s+", {
    trimempty = true
})

local function out(line)
    io.stdout:write(line .. "\n")
end
local function finish(code)
    if code == 0 then
        vim.cmd("qall!")
    else
        vim.cmd("cquit " .. code)
    end
end

-- mason.nvim is lazy-loaded by some configs: load it explicitly.
local ok_lazy, lazy = pcall(require, "lazy")
if ok_lazy then
    pcall(lazy.load, {
        plugins = {"mason.nvim"}
    })
end
local ok_registry, registry = pcall(require, "mason-registry")
if not ok_registry then
    out("FAIL     mason.nvim is not available in this profile (run shell::nvim::plugin::sync first)")
    finish(3)
end

local refreshed = false
registry.refresh(function()
    refreshed = true
end)
vim.wait(120000, function()
    return refreshed
end, 100)

local failed, pending = 0, 0
for _, name in ipairs(names) do
    local ok, pkg = pcall(registry.get_package, name)
    if not ok then
        out("FAIL     " .. name .. " (unknown Mason package)")
        failed = failed + 1
    elseif pkg:is_installed() then
        out("ok       " .. name .. " (already installed)")
    else
        pending = pending + 1
        pkg:install({}, function(success, err)
            pending = pending - 1
            if success then
                out("ok       " .. name .. " (installed)")
            else
                failed = failed + 1
                out("FAIL     " .. name .. " (" .. tostring(err) .. ")")
            end
        end)
    end
end

if not vim.wait(wait_ms, function()
    return pending == 0
end, 200) then
    out("FAIL     timed out waiting for " .. pending .. " package(s)")
    finish(124)
end
finish(failed == 0 and 0 or 1)
