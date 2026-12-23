local symbols = {}
local shortcuts = {}
local filetypes = { "bqn", "markdown" }

local function bqn_fence()
  if vim.bo.filetype ~= "markdown" then
    return false
  end
  local parser = vim.treesitter.get_parser(0, "markdown", { error = false })
  if not parser then
    return false
  end
  local row = vim.fn.line(".") - 1
  local root = parser:parse()[1]:root()
  local node = root:named_descendant_for_range(row, 0, row, 0)
  while node and node:type() ~= "code_fence_content" do
    node = node:parent()
  end
  local info = node and node:parent():field("info_string")[1]
  if not info then
    return false
  end
  local text = vim.treesitter.get_node_text(info, 0):lower()
  local attrs = text:match("^%{(.-)%}")
  if text:match("^%S+") == "bqn" or (attrs and (" " .. attrs .. " "):find("%s%.bqn%s")) then
    return node
  end
end

-- bqn-fmt rewrites identifiers, so only run it on explicit request.
local function format_bqn(args)
  local first, last = 0, vim.api.nvim_buf_line_count(0)
  if vim.bo.filetype == "markdown" then
    local node = bqn_fence()
    if not node then
      return vim.notify("Place the cursor inside a BQN fence", vim.log.levels.WARN)
    end
    local start_row, _, end_row, end_col = node:range()
    first, last = start_row, end_row + (end_col > 0 and 1 or 0)
  end
  if args.range > 0 then
    first, last = math.max(first, args.line1 - 1), math.min(last, args.line2)
  end
  if first >= last then
    return
  end
  local lines = vim.api.nvim_buf_get_lines(0, first, last, false)
  local input = table.concat(lines, "\n")
  local result = vim.system({ "bqn-fmt" }, { stdin = input, text = true }):wait(5000)
  if result.code ~= 0 or #result.stdout == 0 and #input > 0 then
    return vim.notify("bqn-fmt failed " .. (result.stderr or ""), vim.log.levels.ERROR)
  end
  if result.stdout ~= input then
    local view = vim.fn.winsaveview()
    vim.api.nvim_buf_set_lines(0, first, last, false, vim.split(result.stdout, "\n"))
    vim.fn.winrestview(view)
  end
end

-- Only bind backslash sequences while editing BQN. Markdown escapes and
-- LaTeX commands elsewhere in the same buffer must remain immediate.
local function setup_markdown(ev)
  local active = false
  local installed = {}
  vim.api.nvim_create_autocmd({ "InsertEnter", "CursorMovedI", "InsertLeave" }, {
    buffer = ev.buf,
    group = vim.api.nvim_create_augroup("BqnMarkdown" .. ev.buf, { clear = true }),
    callback = function(event)
      local enabled = event.event ~= "InsertLeave" and not not bqn_fence()
      if enabled == active then
        return
      end
      active = enabled
      if active then
        for key, glyph in pairs(shortcuts) do
          if vim.fn.maparg(key, "i") == "" then
            vim.keymap.set("i", key, glyph, { buffer = ev.buf })
            installed[key] = true
          end
        end
      else
        for key in pairs(installed) do
          vim.keymap.del("i", key, { buffer = ev.buf })
        end
        installed = {}
      end
    end,
  })
end

local function pick_symbol()
  if vim.bo.filetype ~= "bqn" and not bqn_fence() then
    return
  end
  require("fzf-lua").fzf_exec(symbols, {
    prompt = "BQN symbols> ",
    fzf_opts = { ["--no-multi"] = true, ["--header"] = "Glyph   Shortcut     Name / usage" },
    complete = function(selected, opts, line, col)
      local glyph = selected[1]:match("^%S+")
      -- Insert at the caret in insert mode, after the current character in normal mode.
      local offset = col - 1
      if opts.__CTX.mode ~= "i" then
        offset = offset + #vim.fn.strcharpart(line:sub(col), 0, 1)
      end
      return line:sub(1, offset) .. glyph .. line:sub(offset + 1), offset
    end,
  })
end

return {
  {
    "neovim/nvim-lspconfig",
    opts = {
      servers = {
        bqnlsp = { mason = false, cmd = { "bqnlsp" }, filetypes = { "bqn" }, root_markers = { ".git" } },
      },
    },
  },
  {
    "nvim-treesitter/nvim-treesitter",
    opts = { ensure_installed = { "bqn" } },
    init = function()
      vim.api.nvim_create_autocmd("User", {
        pattern = "TSUpdate",
        callback = function()
          require("nvim-treesitter.parsers").bqn = {
            install_info = {
              url = "https://github.com/shnarazk/tree-sitter-bqn",
              revision = "b4c339b771b1ecd3b6006cc99242f2e270b14abb",
              queries = "queries",
            },
          }
        end,
      })
    end,
  },
  {
    "L3MON4D3/LuaSnip",
    opts = function(_, opts)
      local original = opts.ft_func or require("luasnip.extras.filetype_functions").from_filetype
      opts.ft_func = function()
        return bqn_fence() and { "bqn" } or original()
      end
    end,
  },
  {
    "mlochbaum/BQN",
    ft = filetypes,
    keys = {
      { "<leader>cb", pick_symbol, ft = filetypes, desc = "BQN symbols" },
      { "<C-g>b", pick_symbol, ft = filetypes, mode = "i", desc = "BQN symbols" },
    },
    dependencies = { "L3MON4D3/LuaSnip" },
    init = function()
      vim.filetype.add({ extension = { bqn = "bqn" } })
      vim.api.nvim_create_autocmd("FileType", {
        pattern = filetypes,
        callback = function(ev)
          vim.api.nvim_buf_create_user_command(ev.buf, "BqnFmt", format_bqn, {
            range = true,
            desc = "Expand BQN words in file, fence, or selected lines",
          })
        end,
      })
      vim.api.nvim_create_autocmd("FileType", { pattern = "markdown", callback = setup_markdown })
    end,
    config = function(plugin)
      local runtime = plugin.dir .. "/editors/vim"
      vim.opt.rtp:append(runtime)

      -- Use the same glyph names and keyboard hints as the plugin's F1 help.
      local ls = require("luasnip")
      local snippets = {}
      for _, line in ipairs(vim.fn.readfile(runtime .. "/autoload/bqn.txt")) do
        local glyph, key, names = line:match("^(%S+) %((%S+)%)%s+([^|]+)")
        if glyph then
          shortcuts[key] = glyph
          local label = vim.trim(names):gsub("^;%s*", ""):gsub(" ; ", " / ")
          table.insert(symbols, string.format("%s       %-12s %s", glyph, key, label))
          for name in names:gmatch("[^;/]+") do
            local trigger = name:lower():gsub("%s+", "")
            if trigger ~= "" then
              local description = glyph .. "  " .. key .. "  " .. vim.trim(names)
              table.insert(snippets, ls.snippet({ trig = trigger, dscr = description }, ls.text_node(glyph)))
            end
          end
        end
      end
      ls.add_snippets("bqn", snippets, { key = "bqn-symbols" })
    end,
  },
}
