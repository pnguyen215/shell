-- Mason installs language servers, formatters, linters and debug adapters into the profile's data
-- directory and puts them on PATH. The package list is declarative: `shell::nvim::tools::sync`.
return {
    "mason-org/mason.nvim",
    lazy = false,
    cmd = "Mason",
    opts = {}
}
