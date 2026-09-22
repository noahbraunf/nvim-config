return {
  "zenbones-theme/zenbones.nvim",
  -- Optionally install Lush. Allows for more configuration or extending the colorscheme
  -- If you don't want to install lush, make sure to set g:zenbones_compat = 1
  -- In Vim, compat mode is turned on as Lush only works in Neovim.
  dependencies = "rktjmp/lush.nvim",
  lazy = false,
  priority = 1000,
  -- you can set set configuration options here
  config = function()
    vim.opt.background = "light"
    vim.cmd.colorscheme("zenwritten")

    -- Boost virtual diagnostic backgrounds for better contrast (same hues as zenwritten, more saturated)
    local function get_hl(name)
      return vim.api.nvim_get_hl(0, { name = name, link = false })
    end
    for _, suffix in ipairs({ "Error", "Warn", "Info", "Hint" }) do
      local hl = get_hl("DiagnosticVirtualText" .. suffix)
      if hl.bg then
        -- Darken the existing bg by blending 30% toward the fg color
        local fg = hl.fg or 0x353535
        local r = math.floor(0.7 * bit.rshift(bit.band(hl.bg, 0xFF0000), 16) + 0.3 * bit.rshift(bit.band(fg, 0xFF0000), 16))
        local g = math.floor(0.7 * bit.rshift(bit.band(hl.bg, 0x00FF00), 8) + 0.3 * bit.rshift(bit.band(fg, 0x00FF00), 8))
        local b = math.floor(0.7 * bit.band(hl.bg, 0x0000FF) + 0.3 * bit.band(fg, 0x0000FF))
        vim.api.nvim_set_hl(0, "DiagnosticVirtualText" .. suffix, { fg = hl.fg, bg = r * 0x10000 + g * 0x100 + b })
      end
    end
  end,
}
