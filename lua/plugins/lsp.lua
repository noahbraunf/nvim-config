return {
  {
    "neovim/nvim-lspconfig",
    opts = {
      setup = {
        clangd = function(_, opts)
          opts.capabilities.offsetEncoding = { "utf-16" }
        end,
        rust_analyzer = function()
          return true
        end,
        tinymist = function(_, opts)
          opts.root_dir = function(_, _)
            return vim.fn.getcwd()
          end
        end,
        ocamllsp = function(_, opts)
          opts.root_dir = require("lspconfig").util.root_pattern("*.opam", "*.merlin", ".git")
          opts.cmd = { "ocamllsp", "--fallback-read-dot-merlin" }
        end,
        sourcekit = function(_, opts)
          opts.capabilities.workspace.didChangeWatchedFiles.dynamicRegistration = true
          return true
        end,
        zls = function(_, opts)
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
          --- See [Tinymist Server Configuration](https://github.com/Myriad-Dreamin/tinymist/blob/main/Configuration.md) for references.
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
        },
      },
    },
  },
  {
    "williamboman/mason-lspconfig.nvim",
    opts = {
      ensure_installed = {},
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
