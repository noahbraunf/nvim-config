-- Snacks renders TeX math on demand; image.nvim remains responsible for Markdown.
local renderers = {}
local pending = {}

local function attach(buf)
  if renderers[buf] or pending[buf] or not vim.api.nvim_buf_is_valid(buf) then
    return
  end
  pending[buf] = true
  Snacks.image.terminal.detect(function()
    pending[buf] = nil
    if not vim.api.nvim_buf_is_valid(buf) or not Snacks.image.config.math.enabled then
      return
    end
    if not Snacks.image.terminal.env().placeholders then
      vim.notify("Snacks math requires a terminal with inline Kitty graphics support", vim.log.levels.WARN)
      return
    end
    renderers[buf] = Snacks.image.inline.new(buf)
  end)
end

return {
  {
    "folke/snacks.nvim",
    opts = {
      image = {
        enabled = true,
        doc = { enabled = false },
        math = { enabled = false },
      },
    },
    init = function()
      local group = vim.api.nvim_create_augroup("user.snacks_math", { clear = true })
      vim.api.nvim_create_autocmd("FileType", {
        group = group,
        pattern = "tex",
        callback = function(event)
          if Snacks.image.config.math.enabled then
            attach(event.buf)
          end
        end,
      })
      vim.api.nvim_create_autocmd("BufWipeout", {
        group = group,
        callback = function(event)
          renderers[event.buf] = nil
          pending[event.buf] = nil
        end,
      })
    end,
    keys = {
      {
        "<leader>uM",
        function()
          local config = Snacks.image.config.math
          config.enabled = not config.enabled
          for _, buf in ipairs(vim.api.nvim_list_bufs()) do
            if vim.bo[buf].filetype == "tex" then
              if renderers[buf] then
                renderers[buf]:update()
              elseif config.enabled then
                attach(buf)
              end
            end
          end
          vim.notify("LaTeX math images " .. (config.enabled and "enabled" or "disabled"))
        end,
        desc = "Toggle LaTeX Math Images",
      },
    },
  },
}
