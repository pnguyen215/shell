-- Debugging: nvim-dap with a UI; adapters installed through Mason are set up by mason-nvim-dap.
return {
    "mfussenegger/nvim-dap",
    cmd = {"DapContinue", "DapToggleBreakpoint"},
    dependencies = {"rcarriga/nvim-dap-ui", "nvim-neotest/nvim-nio", "jay-babu/mason-nvim-dap.nvim"},
    keys = {{
        "<F5>",
        function()
            require("dap").continue()
        end,
        desc = "Debug: continue"
    }, {
        "<F10>",
        function()
            require("dap").step_over()
        end,
        desc = "Debug: step over"
    }, {
        "<F11>",
        function()
            require("dap").step_into()
        end,
        desc = "Debug: step into"
    }, {
        "<F12>",
        function()
            require("dap").step_out()
        end,
        desc = "Debug: step out"
    }, {
        "<leader>db",
        function()
            require("dap").toggle_breakpoint()
        end,
        desc = "Debug: toggle breakpoint"
    }, {
        "<leader>du",
        function()
            require("dapui").toggle()
        end,
        desc = "Debug: toggle UI"
    }},
    config = function()
        local dap, dapui = require("dap"), require("dapui")
        dapui.setup()
        require("mason-nvim-dap").setup({
            ensure_installed = {},
            automatic_installation = false,
            handlers = {}
        })
        dap.listeners.after.event_initialized["dapui"] = function()
            dapui.open()
        end
        dap.listeners.before.event_terminated["dapui"] = function()
            dapui.close()
        end
        dap.listeners.before.event_exited["dapui"] = function()
            dapui.close()
        end
    end
}
