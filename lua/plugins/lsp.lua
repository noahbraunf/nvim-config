return {
  {
    "neovim/nvim-lspconfig",
    opts = {
      diagnostics = {
        virtual_text = {
          current_line = true,
        },
        virtual_lines = false,
      },
      codelens = {
        enabled = true,
      },
      setup = {
        clangd = function(_, opts)
          opts.capabilities.offsetEncoding = { "utf-16" }
        end,
        rust_analyzer = function()
          return true
        end,
        sourcekit = function(_, opts)
          opts.capabilities.workspace.didChangeWatchedFiles.dynamicRegistration = true
          return true
        end,
        -- Register typos_lsp config but don't auto-enable; toggled per-buffer via <leader>uz.
        typos_lsp = function(_, sopts)
          vim.lsp.config("typos_lsp", sopts)
          return true
        end,
      },
      servers = {
        clangd = {
          filetypes = { "c", "cpp", "objc", "objcpp", "metal" },
        },
        tinymist = {
          root_dir = function()
            return vim.fn.getcwd()
          end,
          settings = {
            projectResolution = "lockDatabase",
            exportPdf = "onSave",
            rootPath = "-",
            formatterMode = "typstyle",
            formatterPrintWidth = "80",
          },
        },
        zls = {
          mason = false,
          settings = {
            zls = {
              semantic_tokens = "full",
              enable_build_on_save = true,
            },
          },
        },
        ocamllsp = {
          mason = false,
          cmd = { "ocamllsp", "--fallback-read-dot-merlin" },
        },
        typos_lsp = {},
      },
    },
  },
  {
    "stevearc/conform.nvim",
    opts = {
      formatters_by_ft = {
        tex = { "latexindent" },
      },
      formatters = {
        latexindent = {
          command = "latexindent",
          args = { "-m", "-l" },
          stdin = true,
        },
      },
    },
  },
}
