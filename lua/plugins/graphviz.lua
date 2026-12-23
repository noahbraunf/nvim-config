return {
  {
    "liuchengxu/graphviz.vim",
    ft = "dot",
    -- cmd = { "GraphvizCompile", "GraphvizInteractive", "GraphvizShow" },
    config = function()
      vim.api.nvim_create_autocmd("BufWritePost", {
        pattern = "*.dot",
        command = "GraphvizCompile",
        group = vim.api.nvim_create_augroup("GraphvizAutoCompile", { clear = true }),
      })
      vim.g.graphviz_viewer = vim.fn.expand("~/.local/bin/sioyek")
    end,
  },
}
