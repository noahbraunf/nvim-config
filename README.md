# 💤 LazyVim

A starter template for [LazyVim](https://github.com/LazyVim/LazyVim).
Refer to the [documentation](https://lazyvim.github.io/installation) to get started.

## AI next-edit and FIM completion

Cursortab is configured in `lua/plugins/ai.lua`. **Shift-Enter** accepts an AI suggestion;
Tab remains available for Blink completion and snippet fields. Suggestions appear while typing
in insert mode. Their colors follow the active theme's diff and text highlights.

For hosted completion, create an [Inception API key](https://platform.inceptionlabs.ai/) and
export it in the shell that launches Neovim (for example, in `~/.zshrc`):

```sh
export INCEPTION_API_KEY="your-api-key"
```

`MERCURY_AI_TOKEN` is also supported; `INCEPTION_API_KEY` takes precedence if both are set.
New Neovim sessions default to Mercury next-edit when a key is present, and local Sweep otherwise.
Use `NVIM_AI_PROVIDER=mercury-fim nvim` to start with FIM, or `NVIM_AI_PROVIDER=sweep nvim`
to explicitly keep local completion.

Switch profiles with:

| Command | Completion |
| --- | --- |
| `:AICompletionProvider mercury` | Mercury Edit 2 next-edit predictions (can replace or delete code) |
| `:AICompletionProvider mercury-fim` | Mercury Edit 2 fill-in-the-middle insertions at the cursor |
| `:AICompletionProvider sweep` | Existing local Sweep server at `http://127.0.0.1:8000` |
| `:AICompletionProvider` | Show the active profile |

The selection lasts for this Neovim session. Switching restarts Cursortab's shared daemon,
so other open Neovim instances may need `:CursortabRestart` to reconnect.

Both hosted profiles use `mercury-edit-2` through Inception's dedicated
[next-edit](https://docs.inceptionlabs.ai/capabilities/next-edit) and
[FIM](https://docs.inceptionlabs.ai/capabilities/fim) APIs. They send code context to Inception;
the next-edit provider also sends completion accept/reject feedback. Community dataset contribution
remains disabled. Sweep runs locally and needs its existing server running.

After changing an API key, launch Neovim from a shell with the updated environment; if setting
the environment inside an existing Neovim session, select the Mercury profile again to restart
the daemon with the new key. Use `:CursortabStatus` and `:CursortabShowLog` for troubleshooting.

## Zig documentation comments

Neogen's Zig language configuration lives in `lua/user/neogen_zig.lua` and is registered by
`lua/plugins/neogen.lua`. It uses the Zig parser provided by the enabled LazyVim Zig extra.

- `<leader>cn` or `:Neogen`: document the nearest supported declaration.
- `:Neogen func`: document a function.
- `:Neogen class`: document a named struct, enum, union, or opaque type above its declaration.
- `:Neogen type`: document a namespace constant/variable, field, or enum variant.
- `:Neogen file`: insert namespace documentation at the start of the file.

Function comments fill in parameter names/types (including `comptime`, `noalias`, `anytype`, and
variadic arguments), the return type, and error sets. Descriptions are editable snippet fields.
For example, `initContiguous` generates:

```zig
/// [TODO:description]
///
/// Parameters:
/// - `shape: [Rank]usize`: [TODO:parameter]
///
/// Returns (`error{Overflow}!Self`): [TODO:return]
///
/// Errors (`error{Overflow}`): [TODO:throw]
/// - `error.Overflow`: [TODO:throw]
```

Use **Tab** to advance through the summary, parameters, return description, and errors;
**Shift-Tab** goes back. Names and types are filled from the signature. Completion remains available
inside descriptions; select a suggestion explicitly to accept it with Tab. Automatic completion
selection is disabled only while a Zig doc snippet is active, so it does not consume snippet jumps.

For inferred or named error sets, the template also lists direct `return error.Name` expressions
from the current function. It does not inspect nested methods or resolve propagated errors from
`try` calls; complete the editable error overview as needed.

The template uses `///` for declarations and `//!` for file documentation, with the existing
LuaSnip integration. Local variables cannot receive Zig doc comments;
inline declarations need their own line before Neogen can document them individually.
Methods inside containers returned by generic/comptime functions are supported, including when
the cursor is in the indentation before the method declaration.

The [official Zig guidance](https://ziglang.org/documentation/master/#Doc-Comment-Guidance) is:

- Leave out information already apparent from the documented name.
- Repeat useful documentation across similar functions so editors and tools can show it for each one.
- Use **assume** for invariants whose violation causes unchecked Illegal Behavior.
- Use **assert** for invariants whose violation causes safety-checked Illegal Behavior.

The parameter, return, and error sections are Markdown documentation rather than Doxygen tags.
For placement rules, see [Doc Comments](https://ziglang.org/documentation/master/#Doc-Comments) and
[Top-Level Doc Comments](https://ziglang.org/documentation/master/#Top-Level-Doc-Comments).

## BQN

Use `<leader>cb` in normal mode or `Ctrl-G b` in insert mode to search symbols
with fzf. Press Enter to insert one. Alternatively type `\d` for `↕`, or type
`range` and accept the Blink suggestion. See `:help bqn-keymap` for the layout.

Tree-sitter highlighting and symbol input work in BQN files and Markdown
fences labeled `bqn` or `{.bqn #example}`. Run `:BqnFmt` to expand words in the
current file, BQN fence, or selected lines. This is manual because word
expansion can change identifiers. In standalone BQN files, use `K` for hover
help from bqnlsp.

LazyVim manages the editor plugin and parser. Put the external tools on PATH.
The tested macOS builds used [bqn-fmt](https://github.com/slotThe/bqn-fmt)
at `e78f942` (build with `cargo build --locked --release`) and
[CBQN](https://github.com/dzaima/CBQN) at `33b9593` (`make shared-o3`).
For [bqnlsp](https://git.sr.ht/~detegr/bqnlsp) at `c941085`, apply
[the compatibility patch](docs/bqn/bqnlsp-cbqn.patch) with `git apply` in the
server checkout before following its manual build instructions. This gives
the embedded compiler an absolute base path as required by CBQN. Install
`libcbqn.dylib` alongside the `bqnlsp` executable.
