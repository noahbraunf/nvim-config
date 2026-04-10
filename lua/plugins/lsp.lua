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
      },
      servers = {
        clangd = {
          filetypes = { "c", "cpp", "objc", "objcpp", "metal" },
        },
        tinymist = {
          filetypes = { "typst", "typ" },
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
          root_markers = { "*.opam", ".merlin", ".git" },
        },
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
