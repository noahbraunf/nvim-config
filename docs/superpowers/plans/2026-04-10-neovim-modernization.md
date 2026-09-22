# Neovim 0.11/0.12/0.13 Modernization Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Modernize the Neovim configuration to use built-in 0.11/0.12/0.13 features while preserving full LazyVim compatibility.

**Architecture:** All changes go into the existing LazyVim config files (options.lua, keymaps.lua, lsp.lua). New features are added via native Neovim APIs. No new files created.

**Tech Stack:** Neovim 0.13-dev, LazyVim, Lua

---

### Task 1: Fix mason Python resolution

**Files:**
- Modify: `lua/config/options.lua:1-4`

Mason's pypi installer runs `python3 -m venv` which fails because the system `python3` is a uv symlink (`~/.local/bin/python3` -> uv-managed Python) that breaks `ensurepip`. Homebrew Python at `/opt/homebrew/bin/python3` works. Prepend it to Neovim's PATH so mason finds it first.

- [ ] **Step 1: Add PATH fix to options.lua**

Add this as the first line of `lua/config/options.lua`, before any other options:

```lua
-- Fix mason: uv-managed python3 symlink breaks `python3 -m venv`.
-- Prepend Homebrew Python so mason's pypi installer finds a working python3.
vim.env.PATH = "/opt/homebrew/bin:" .. vim.env.PATH
```

- [ ] **Step 2: Verify**

Open Neovim, run `:Mason`, try installing a Python-based tool (e.g. `:MasonInstall pyright`). It should succeed without `ensurepip` errors.

- [ ] **Step 3: Commit**

```bash
git add lua/config/options.lua
git commit -m "fix: prepend Homebrew Python to PATH for mason pypi installs"
```

---

### Task 2: Remove deprecated blank line keymaps

**Files:**
- Modify: `lua/config/keymaps.lua:11-15`

`<A-j>`/`<A-k>` for adding blank lines are replaced by built-in `]<Space>`/`[<Space>` (Neovim 0.11). Removing them also restores LazyVim's `<A-j>`/`<A-k>` "Move Lines" functionality which was being overridden.

Note: `<C-j>`/`<C-k>` (delete blank lines) are kept — these are custom functionality not available built-in. They do override LazyVim's `<C-j>`/`<C-k>` window navigation, but the user has been using them intentionally.

- [ ] **Step 1: Remove the two `<A-j>`/`<A-k>` keymaps**

Remove lines 11-15 from `lua/config/keymaps.lua`:

```lua
-- Map <A-j> to add a blank line below the cursor in paste mode and restore cursor position
vim.keymap.set("n", "<A-j>", ":set paste<CR>m`o<Esc>``:set nopaste<CR>", { silent = true })

-- Map <A-k> to add a blank line above the cursor in paste mode and restore cursor position
vim.keymap.set("n", "<A-k>", ":set paste<CR>m`O<Esc>``:set nopaste<CR>", { silent = true })
```

After removal, `keymaps.lua` should be:

```lua
-- Keymaps are automatically loaded on the VeryLazy event
-- Default keymaps that are always set: https://github.com/LazyVim/LazyVim/blob/main/lua/lazyvim/config/keymaps.lua
-- Add any additional keymaps here
-- Define mappings using vim.keymap.set
-- Map <C-j> to delete blank lines below the cursor and restore the cursor position
vim.keymap.set("n", "<C-j>", "m`:silent +g/\\m^\\s*$/d<CR>``:noh<CR>", { silent = true })

-- Map <C-k> to delete blank lines above the cursor and restore the cursor position
vim.keymap.set("n", "<C-k>", "m`:silent -g/\\m^\\s*$/d<CR>``:noh<CR>", { silent = true })

vim.keymap.set("n", "<leader><CR>", ":make<CR>", { noremap = true, silent = true })
```

- [ ] **Step 2: Verify**

Open Neovim. Test: `]<Space>` adds blank line below, `[<Space>` adds above. `<A-j>`/`<A-k>` now move lines (LazyVim default).

- [ ] **Step 3: Commit**

```bash
git add lua/config/keymaps.lua
git commit -m "refactor: remove blank line keymaps, use built-in ]<Space>/[<Space>"
```

---

### Task 3: Update LSP configuration

**Files:**
- Modify: `lua/plugins/lsp.lua`

Three changes:
1. Replace deprecated `require("lspconfig").util.root_pattern()` in ocamllsp setup with `root_markers` in server config
2. Move ocamllsp `cmd` from setup function to server config
3. Remove redundant `mason-org/mason-lspconfig.nvim` spec (tinymist is already in `servers` table, LazyVim auto-includes it in mason's `ensure_installed`)

- [ ] **Step 1: Update ocamllsp and remove redundant mason-lspconfig spec**

Replace the full content of `lua/plugins/lsp.lua` with:

```lua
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
```

Key changes:
- `ocamllsp` setup function removed entirely — `cmd` and `root_markers` moved into server config
- `root_markers` uses `".merlin"` (file) instead of `"*.merlin"` (glob) — `root_markers` matches filenames, not globs
- Entire `mason-org/mason-lspconfig.nvim` spec removed (was only there for `ensure_installed = { "tinymist" }` which is redundant)

- [ ] **Step 2: Verify**

Open an OCaml file in a project with `.merlin` or `.opam`. Run `:lsp` (or `:LspInfo` if on older LazyVim) and confirm ocamllsp attaches with the correct root directory.

- [ ] **Step 3: Commit**

```bash
git add lua/plugins/lsp.lua
git commit -m "refactor: modernize LSP config, use root_markers, remove redundant mason-lspconfig spec"
```

---

### Task 4: Add modern Neovim options

**Files:**
- Modify: `lua/config/options.lua`

- [ ] **Step 1: Add new options to options.lua**

Add at the top of `lua/config/options.lua` (after the PATH fix from Task 1):

```lua
-- Modern Neovim 0.11/0.12 options
vim.o.winborder = "rounded"    -- Global border for all floating windows
vim.o.pumborder = "rounded"    -- Border for completion popup menu
vim.o.exrc = true              -- Load project-local .nvim.lua config files (with trust prompt)
```

- [ ] **Step 2: Verify**

Open Neovim. Hover over a symbol with `K` — the hover window should have rounded borders. Trigger completion — the popup menu should have a border. Create a `.nvim.lua` in a project directory and open a file there — Neovim should prompt to trust it.

- [ ] **Step 3: Commit**

```bash
git add lua/config/options.lua
git commit -m "feat: add winborder, pumborder, and exrc options"
```

---

### Task 5: Configure diagnostic virtual_text current_line and virtual_lines toggle

**Files:**
- Modify: `lua/plugins/lsp.lua` (diagnostic config)
- Modify: `lua/config/keymaps.lua` (toggle keymap)

Two features:
1. Default: show diagnostic virtual text only on the current line (less clutter)
2. Toggle: `<leader>uv` switches between current-line virtual text and full virtual lines below code

- [ ] **Step 1: Add diagnostic config to lsp.lua**

In `lua/plugins/lsp.lua`, update the `nvim-lspconfig` opts to include diagnostic overrides:

```lua
{
    "neovim/nvim-lspconfig",
    opts = {
      diagnostics = {
        virtual_text = {
          current_line = true,
        },
        virtual_lines = false,
      },
      -- ... rest of setup/servers unchanged
    },
},
```

This merges with LazyVim's diagnostic defaults (keeping spacing, source, prefix settings) but adds `current_line = true`.

- [ ] **Step 2: Add virtual_lines toggle keymap**

Add to the end of `lua/config/keymaps.lua`:

```lua
-- Toggle diagnostic virtual lines (replaces lsp_lines.nvim)
Snacks.toggle({
  name = "Diagnostic Virtual Lines",
  get = function()
    return vim.diagnostic.config().virtual_lines ~= false
  end,
  set = function(state)
    if state then
      vim.diagnostic.config({ virtual_lines = true, virtual_text = false })
    else
      vim.diagnostic.config({
        virtual_lines = false,
        virtual_text = { current_line = true, spacing = 4, source = "if_many", prefix = "icons" },
      })
    end
  end,
}):map("<leader>uv")
```

**Keymap check:** `<leader>uv` is not used by LazyVim (existing `<leader>u` toggles: uf, uF, us, uw, uL, ud, ul, uc, uA, uT, ub, uD, ua, ug, uS, uZ, uz, uh, ui, uI, ur).

- [ ] **Step 3: Verify**

Open a file with diagnostics. Virtual text should only appear on the current line. Press `<leader>uv` — diagnostics should render as lines below the code. Press again — back to current-line virtual text.

- [ ] **Step 4: Commit**

```bash
git add lua/plugins/lsp.lua lua/config/keymaps.lua
git commit -m "feat: diagnostic current_line virtual text with virtual_lines toggle"
```

---

### Task 6: Enable LSP code lenses

**Files:**
- Modify: `lua/plugins/lsp.lua`

LazyVim has code lens support built in but disabled by default. Enable it.

- [ ] **Step 1: Add codelens config to lsp.lua**

In `lua/plugins/lsp.lua`, add to the `nvim-lspconfig` opts:

```lua
codelens = {
  enabled = true,
},
```

- [ ] **Step 2: Verify**

Open a Rust, Haskell, or Lua file where the LSP provides code lenses (e.g., "Run" / "Debug" / reference counts). Lenses should appear as virtual text above functions. `<leader>cc` runs the lens, `<leader>cC` refreshes them (LazyVim defaults).

- [ ] **Step 3: Commit**

```bash
git add lua/plugins/lsp.lua
git commit -m "feat: enable LSP code lenses"
```

---

### Task 7: Add keymaps for new built-in features

**Files:**
- Modify: `lua/config/keymaps.lua`

Add keymaps for `:lsp` (0.12), `:Undotree` (0.12), and `:DiffTool` (0.12).

- [ ] **Step 1: Add keymaps**

Add to the end of `lua/config/keymaps.lua`:

```lua
-- :lsp command (0.12) — unified LSP management
vim.keymap.set("n", "<leader>cL", "<cmd>lsp<cr>", { desc = "LSP Management" })

-- Built-in Undotree (0.12)
vim.keymap.set("n", "<leader>U", function()
  vim.cmd.packadd("nvim.undotree")
  vim.cmd("Undotree")
end, { desc = "Undotree" })

-- Built-in DiffTool (0.12)
vim.keymap.set("n", "<leader>D", function()
  vim.cmd.packadd("nvim.difftool")
  vim.cmd("DiffTool")
end, { desc = "DiffTool" })
```

**Keymap checks:**
- `<leader>cL` — `<leader>cl` (lowercase) is LazyVim's "Lsp Info" via Snacks picker. Uppercase `L` is free.
- `<leader>U` — not used by LazyVim or any installed plugin.
- `<leader>D` — not used. `<leader>d` prefix is for DAP, but `<leader>D` (single key) is free.

- [ ] **Step 2: Verify**

Test each keymap:
- `<leader>cL` should open the `:lsp` interactive management UI
- `<leader>U` should open the undo tree navigator
- `<leader>D` should open the diff tool

- [ ] **Step 3: Commit**

```bash
git add lua/config/keymaps.lua
git commit -m "feat: add keymaps for :lsp, :Undotree, :DiffTool"
```

---

### Task 8: Enable treesitter incremental node selection

**Files:**
- Modify: `lua/config/keymaps.lua`

Neovim 0.12 adds built-in treesitter node selection in visual mode: `an` (expand to parent), `in` (shrink to child), `]n` (next sibling), `[n` (prev sibling).

`]n`/`[n` work out of the box. However, `an`/`in` conflict with mini.ai which intercepts `a`/`i` in visual/operator-pending mode. To avoid this, add explicit keymaps for expand/shrink that bypass mini.ai.

- [ ] **Step 1: Add treesitter selection keymaps**

Add to the end of `lua/config/keymaps.lua`:

```lua
-- Treesitter incremental node selection (0.12)
-- ]n/[n (next/prev sibling) work natively in visual mode.
-- an/in (expand/shrink) conflict with mini.ai, so we map explicit alternatives:
vim.keymap.set("x", "<Tab>", "an", { desc = "Expand TS Selection", remap = true })
vim.keymap.set("x", "<S-Tab>", "in", { desc = "Shrink TS Selection", remap = true })
```

**Keymap checks:**
- `<Tab>` in visual mode — not used by LazyVim (Tab in insert mode is blink.cmp, but visual mode Tab is free)
- `<S-Tab>` in visual mode — not used by LazyVim

These use `remap = true` so they feed through to the built-in `an`/`in` text objects after mini.ai passes on them... Actually, mini.ai will still intercept `a` before `n` arrives. The `remap = true` approach with `an` as the RHS might still hit mini.ai.

Alternative approach — use the Neovim API directly:

```lua
-- Treesitter incremental node selection (0.12)
-- ]n/[n (next/prev sibling) work natively in visual mode.
-- Expand/shrink bypass mini.ai by calling the selection API directly:
vim.keymap.set("x", "<Tab>", function()
  local node = vim.treesitter.get_node()
  if node then
    local parent = node:parent()
    if parent then
      local sr, sc, er, ec = parent:range()
      vim.api.nvim_buf_set_mark(0, "<", sr + 1, sc, {})
      vim.api.nvim_buf_set_mark(0, ">", er + 1, ec - 1, {})
      vim.cmd("normal! gv")
    end
  end
end, { desc = "Expand TS Selection" })

vim.keymap.set("x", "<S-Tab>", function()
  local node = vim.treesitter.get_node()
  if node then
    local child = node:child(0)
    if child then
      local sr, sc, er, ec = child:range()
      vim.api.nvim_buf_set_mark(0, "<", sr + 1, sc, {})
      vim.api.nvim_buf_set_mark(0, ">", er + 1, ec - 1, {})
      vim.cmd("normal! gv")
    end
  end
end, { desc = "Shrink TS Selection" })
```

- [ ] **Step 2: Verify**

Open any file with treesitter support. Enter visual mode with `v`, place cursor inside a function body. Press `<Tab>` repeatedly — selection should expand through syntax nodes (expression -> statement -> block -> function). Press `<S-Tab>` to shrink. Press `]n`/`[n` to move between siblings.

- [ ] **Step 3: Commit**

```bash
git add lua/config/keymaps.lua
git commit -m "feat: treesitter incremental node selection keymaps"
```

---

## Final File State Summary

**`lua/config/options.lua`** — adds: PATH fix, winborder, pumborder, exrc
**`lua/config/keymaps.lua`** — removes: `<A-j>`/`<A-k>`; adds: `<leader>uv`, `<leader>cL`, `<leader>U`, `<leader>D`, `<Tab>`/`<S-Tab>` in visual
**`lua/plugins/lsp.lua`** — removes: redundant mason-lspconfig spec, deprecated ocamllsp setup function; adds: root_markers, cmd in server config, diagnostic current_line, codelens enabled

## New Keymaps Reference

| Keymap | Mode | Action | Source |
|--------|------|--------|--------|
| `]<Space>` / `[<Space>` | n | Add blank line below/above | Built-in 0.11 |
| `<leader>uv` | n | Toggle diagnostic virtual lines | Custom |
| `<leader>cL` | n | `:lsp` management UI | Custom |
| `<leader>U` | n | Undotree | Custom |
| `<leader>D` | n | DiffTool | Custom |
| `<Tab>` | x | Expand treesitter selection | Custom |
| `<S-Tab>` | x | Shrink treesitter selection | Custom |
| `]n` / `[n` | x | Next/prev sibling node | Built-in 0.12 |
| `<leader>cc` | n | Run code lens | LazyVim default |
| `<leader>cC` | n | Refresh code lenses | LazyVim default |
