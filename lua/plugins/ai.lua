local providers = {
  mercury = {
    type = "mercuryapi",
    url = "https://api.inceptionlabs.ai",
    model = "mercury-edit-2",
    completion_timeout = 5000,
  },
  ["mercury-fim"] = {
    type = "fim",
    url = "https://api.inceptionlabs.ai",
    completion_path = "/v1/fim/completions",
    model = "mercury-edit-2",
    temperature = 0,
    top_k = -1,
    context_size = 4096,
    max_tokens = 512,
    completion_timeout = 5000,
  },
  sweep = {
    type = "sweep",
    url = "http://127.0.0.1:8000",
    model = "sweep-local",
    temperature = 0,
    context_size = 4096,
    max_tokens = 512,
  },
}
local provider_names = { "mercury", "mercury-fim", "sweep" }

local function mercury_key_env()
  for _, name in ipairs({ "INCEPTION_API_KEY", "MERCURY_AI_TOKEN" }) do
    if vim.env[name] and vim.env[name]:match("%S") then
      return name
    end
  end
end

local function provider_config(name)
  local provider = vim.deepcopy(providers[name])
  if name ~= "sweep" then
    provider.api_key_env = mercury_key_env() or "INCEPTION_API_KEY"
  end
  return provider
end

local active_provider

return {
  "cursortab/cursortab.nvim",
  commit = "dc9d289fac0a72ea6335aefce9098b69ed54cdbe",
  lazy = false,
  build = "cd server && go build",
  opts = function()
    -- Prefer hosted next-edit when authenticated; retain the local setup otherwise.
    active_provider = vim.env.NVIM_AI_PROVIDER
    if not active_provider or active_provider == "" then
      active_provider = mercury_key_env() and "mercury" or "sweep"
    end
    assert(providers[active_provider], "NVIM_AI_PROVIDER must be mercury, mercury-fim, or sweep")

    return {
      contribute_data = false,
      keymaps = {
        accept = false,
        partial_accept = false,
        trigger = false,
      },
      ui = { completions = { addition_style = "highlight" } },
      behavior = {
        enabled_modes = { "insert" },
        text_change_debounce = 120,
        idle_completion_delay = -1,
        cursor_prediction = { enabled = false },
      },
      provider = provider_config(active_provider),
      blink = { enabled = false },
    }
  end,
  config = function(_, opts)
    local cursortab = require("cursortab")
    cursortab.setup(opts)
    require("user.ai_highlights").setup()

    vim.api.nvim_create_user_command("AICompletionProvider", function(command)
      local name = command.args
      if name == "" then
        vim.notify("AI completion provider: " .. active_provider)
        return
      end
      if not providers[name] then
        vim.notify("Choose mercury, mercury-fim, or sweep", vim.log.levels.ERROR)
        return
      end
      if name ~= "sweep" and not mercury_key_env() then
        vim.notify("Set INCEPTION_API_KEY (or MERCURY_AI_TOKEN) before selecting Mercury", vim.log.levels.WARN)
        return
      end

      local updated = vim.deepcopy(opts)
      -- Replace the entire provider so localhost URLs and endpoint paths cannot leak across profiles.
      updated.provider = provider_config(name)
      require("cursortab.config").setup(updated)
      active_provider = name
      cursortab.restart()
      vim.notify("AI completion provider: " .. name)
    end, {
      nargs = "?",
      desc = "Show or switch the AI completion provider",
      complete = function(prefix)
        return vim.tbl_filter(function(name)
          return vim.startswith(name, prefix)
        end, provider_names)
      end,
    })

    vim.keymap.set("i", "<S-CR>", function()
      cursortab.accept()
    end, { desc = "Accept AI suggestion" })
  end,
}
