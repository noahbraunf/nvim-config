return {
  "ibhagwan/fzf-lua",
  keys = {
    -- Binds the picker to LazyVim's default virtual environment keymap
    {
      "<leader>cv",
      function()
        local fzf = require("fzf-lua")
        local mamba_path = vim.fn.expand("~/.local/share/mamba/envs")

        -- 1. Find all python executables in your specific Mamba path
        -- This finds the executable and formats the output to show the env name clearly
        local cmd = string.format("fd '^python$' %s --full-path --max-depth 3 --color never", mamba_path)

        fzf.fzf_exec(cmd, {
          prompt = "Mamba Envs> ",
          -- Cleans up the long path string in the UI so you only see: "env_name [path]"
          fn_transform = function(x)
            local env_name = x:match("envs/([^/]+)/bin/python") or x
            return string.format("%s\t(%s)", env_name, x)
          end,
          actions = {
            ["default"] = function(selected)
              if not selected or #selected == 0 then
                return
              end

              -- 2. Extract the true path back out from the selection
              local target_path = selected[1]:match("%((.-)%)") or selected[1]

              -- 3. Update the Neovim global python provider path configuration
              vim.g.python3_host_prog = target_path

              -- 4. Notify your active LSP clients (like pyright) to restart with the new path
              local clients = vim.lsp.get_clients({ name = "pyright" })
              for _, client in ipairs(clients) do
                if client.settings then
                  client.settings.python = vim.tbl_deep_extend("force", client.settings.python or {}, {
                    pythonPath = target_path,
                  })
                else
                  client.config.settings = vim.tbl_deep_extend("force", client.config.settings or {}, {
                    python = { pythonPath = target_path },
                  })
                end
                client:notify("workspace/didChangeConfiguration", { settings = nil })
              end

              vim.notify("Switched Python environment to: " .. target_path, vim.log.levels.INFO)
            end,
          },
        })
      end,
      desc = "Select Mamba Environment (Custom)",
    },
  },
}
