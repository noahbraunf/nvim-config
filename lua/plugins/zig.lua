return {
  "ziglang/zig.vim",
  ft = "zig",
  init = function()
    vim.g.zig_fmt_autosave = 0
    vim.api.nvim_create_autocmd("FileType", {
      pattern = "zig",
      callback = function()
        local root = vim.fs.find({ "build.zig", ".git" }, { upward = true })[1]
        if root and root:match("build%.zig") then
          vim.cmd("compiler zig_build")
        else
          vim.cmd("compiler zig_build_exe")
        end
      end,
    })
  end,
}
