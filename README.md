# 🖥️ terminaut.nvim

Keep your terminal sessions close, without tying them to a single split.
Terminaut gives them a persistent home in Neovim, with a panel for switching
between shells and project commands.

## ✨ Features

- **Persistent sessions**: hide the panel without stopping terminal jobs.
- **Terminal sidebar**: select, rename, reorder, and close sessions.
- **Shell picker**: launch detected shells or add your own profiles.
- **Terminal keymaps**: use the defaults or add buffer-local actions.
- **Process-aware names**: show foreground commands where supported.

## ⚡ Requirements

- Neovim >= **0.11.0**
- A [Nerd Font](https://www.nerdfonts.com/) is recommended for icons.

## 📦 Installation

Add Terminaut to your [lazy.nvim](https://github.com/folke/lazy.nvim) plugins:

```lua
{
  "alexnole/terminaut.nvim",
  ---@type terminaut.Config
  opts = {},
  keys = {
    {
      "<leader>tt",
      function() require("terminaut").toggle() end,
      desc = "Toggle terminal panel",
    },
    {
      "<leader>tn",
      function() require("terminaut").create() end,
      desc = "New terminal",
    },
  },
}
```

## 🚀 Usage

Run `:Terminaut` to open or hide the panel. Terminals keep running while hidden;
the last selected session is shown when you open it again.

With a single terminal, left-click `+` in the winbar to create another terminal
with the configured shell, or right-click it to pick a shell profile. With
several terminals, select one from the sidebar using `<CR>` or a double-click.

### Commands

| Command | Action |
| --- | --- |
| `:Terminaut` | Toggle the panel. |
| `:Terminaut new` | Create a terminal with the configured shell. |
| `:Terminaut show`, `hide`, `toggle` | Control the panel. |
| `:Terminaut select {id}` | Select a terminal by ID. |
| `:Terminaut rename [id] {name}` | Rename a terminal; defaults to the current one. |
| `:Terminaut close [id]` | Close a terminal; defaults to the current one. |
| `:Terminaut move {position}` | Move the current terminal in the list. |
| `:Terminaut move {id} {position}` | Move a terminal in the list. |
| `:TerminautOpenFile` | Open the file under the cursor. |

### Default keymaps

| Mode | Key | Action |
| --- | --- | --- |
| Terminal | `<Esc>` twice | Leave terminal mode. |
| Normal | `q` | Hide the panel. |
| Normal | `gf` | Open the file under the cursor. |

The sidebar also has `a` (new terminal), `A` (pick a shell), `r` (rename),
`d` (close), and `<CR>` (select). Closing asks for confirmation if a child
process is running or cannot be checked.

## ⚙️ Configuration

Call `require("terminaut").setup(opts)` during startup to apply options and
register commands.

<details>
<summary>Default Settings</summary>

```lua
---@type terminaut.ConfigResolved
local defaults = {
  height = 15,
  layout = "horizontal",
  float = {
    width = 0.8,
    height = 0.8,
    border = "rounded",
  },
  start_insert = true,
  auto_insert = true,
  auto_close = true,
  shell = vim.o.shell,
  profiles = {},
  sidebar = {
    position = "right",
    width = 24,
  },
  keys = {
    term_normal = {
      "<Esc>",
      "term_normal",
      mode = "t",
      expr = true,
      desc = "Double escape to normal mode",
    },
    hide = { "q", "hide", mode = "n", desc = "Hide the terminal panel" },
    open_file = { "gf", "open_file", mode = "n", desc = "Open the file under the cursor" },
  },
}
```

Set `layout = "float"` to show the terminal in a centered floating window.
`float.width` and `float.height` accept a proportion below `1` or an absolute
cell size of `1` or greater. The window resizes with the editor and is bounded
by the available screen size. `float.border` accepts `"none"`, `"single"`,
`"double"`, `"rounded"`, `"solid"`, or `"shadow"`. When multiple terminals are
open, the sidebar follows `sidebar.position` in both layouts; it remains hidden
for a single terminal.

`setup()` deep-merges user options with these defaults. It returns `true` on
success or `nil, error` when validation fails; invalid options leave the
previous configuration unchanged.

Change the layout during a session with `require("terminaut").set_layout("float")`
or `set_layout("horizontal")`. `require("terminaut").cycle_layout()` switches
between the two layouts. The equivalent commands are `:Terminaut layout float`,
`:Terminaut layout horizontal`, and `:Terminaut layout` (or
`:Terminaut layout cycle`) to cycle. Changes apply immediately when the panel is
visible and take effect the next time it is shown otherwise.

Change the sidebar position with `require("terminaut").set_sidebar_position("left")`
or `"right"`, or call `require("terminaut").cycle_sidebar_position()` to switch
between sides. `:Terminaut sidebar [left|right|cycle]` provides the same controls.
Changes apply immediately when the panel is visible.

</details>

<details>
<summary>Custom Keymaps</summary>

Each `keys` entry is `{ lhs, action, ...keymap_opts }`. Modes are `"n"`, `"t"`,
or a list of those; the default is `"n"`. Mappings are silent unless
`silent = false`. Set a default mapping to `false` to disable it.

Actions are `"term_normal"`, `"hide"`, `"open_file"`, `"nav_h"`, `"nav_j"`,
`"nav_k"`, `"nav_l"`, or a callback receiving `{ id, buf }`. The `nav_*`
actions pass the key through in a floating window and switch Neovim windows in
a split. In normal mode, `nav_h`/`nav_l` navigate between the terminal and
sidebar according to `sidebar.position`. They are available but not mapped by
default. Supported keymap options are `mode`,
`desc`, `expr`, `silent`,
`nowait`, `remap`, and `replace_keycodes`.

```lua
require("terminaut").setup({
  keys = {
    hide = { "<leader>q", "hide", mode = "n" },
    open_file = false,
    nav_h = { "<C-h>", "nav_h", mode = "t", expr = true },
    info = {
      "<F7>",
      function(ctx)
        print(("Terminal %d uses buffer %d"):format(ctx.id, ctx.buf))
      end,
      mode = "n",
      desc = "Show terminal info",
    },
  },
})
```

</details>

<details>
<summary>Shell Profiles</summary>

The picker combines available built-in shells with configured profiles.
Unavailable built-in executables are skipped; a profile with the same name
replaces the existing entry.

| Platform | Detected profiles |
| --- | --- |
| Linux | `bash`, `zsh`, `fish`, `pwsh`, and `tmux` (unless already inside tmux). |
| macOS | The same shells; `bash`, `zsh`, and `fish` start as login shells. |
| Windows | PowerShell 7 when available, otherwise Windows PowerShell; Git Bash, Command Prompt, and installed WSL distributions. Docker Desktop's internal WSL distributions are excluded. |

Custom profiles accept `cmd` or `path`, with optional `args`, `env`, and
`icon`. Arguments are appended to the command.

```lua
require("terminaut").setup({
  profiles = {
    {
      name = "Project Fish",
      path = "/usr/bin/fish",
      args = { "--login" },
      env = { PROJECT_ENV = "development" },
      icon = "",
    },
  },
})
```

Process names follow the foreground process on Linux and macOS. On Windows
they are inferred from the process tree and may reflect a background process.
Detection depends on available operating-system facilities and installed
shells.

</details>

<details>
<summary>Per-terminal Options</summary>

`create()`, `toggle()`, and `focus()` accept `terminaut.CreateOpts`. The
`start_insert`, `auto_insert`, and `auto_close` options override their global
settings for the new terminal. Options are captured at creation; later
`setup()` calls affect new terminals only.

```lua
---@type terminaut.CreateOpts
local opts = {
  name = "Project",
  icon = "",
  cwd = vim.fn.getcwd(),
  env = { PROJECT_ENV = "development" },
  count = 2,
  start_insert = false,
  auto_insert = true,
  auto_close = false,
}
```

`count` must be a positive integer and defaults to `vim.v.count1`. `env` is a
map of string variable names to string values.

</details>

## 📚 Lua API

### Quick start

Focus the project shell, creating it if no matching session exists:

```lua
local terminaut = require("terminaut")

local ok, err = terminaut.focus(nil, { cwd = vim.fn.getcwd() })
if not ok then
  vim.notify(err, vim.log.levels.ERROR)
end
```

<details>
<summary>API Reference</summary>

```lua
local terminaut = require("terminaut")
```

| Signature | Return |
| --- | --- |
| `setup(opts?)` | `opts: terminaut.Config`; `true` or `nil, error` |
| `create(cmd?, opts?)` | `cmd: terminaut.Command`, `opts: terminaut.CreateOpts`; `id` or `nil, error` |
| `show()` / `hide()` | `true` or `nil, error` |
| `toggle(cmd?, opts?)` / `focus(cmd?, opts?)` | `cmd: terminaut.Command`, `opts: terminaut.CreateOpts`; `true` or `nil, error` |
| `select(id)` / `close(id)` | `id: integer`; `true` or `nil, error` |
| `rename(id, name)` | `id: integer`, `name: string`; `true` or `nil, error` |
| `move(id, position)` | `id: integer`, `position: integer`; `true` or `nil, error` |
| `list()` | `terminaut.TerminalInfo[]` snapshots |
| `current()` | `id?` |

`create()` always starts a new terminal. `toggle()` and `focus()` reuse an
existing terminal when command, normalized working directory, environment, and
count match. A command string runs through the user's shell; an argument list
runs directly. Those forms have distinct identities. Name, icon, and
insert/close options do not affect identity.

Without arguments, `toggle()` hides a visible panel or shows it again, creating
a terminal if needed. With arguments, it hides the panel if the matching
terminal is already selected and the panel is visible. `focus()` focuses the
current terminal (creating one if needed), and hides it only if it already has
focus. With arguments, it focuses the matching or newly created terminal.

`list()` returns snapshots; editing them does not change Terminaut's state.
Each item has this shape:

```lua
---@class terminaut.TerminalInfo
---@field id integer
---@field name string
---@field default_name? string
---@field auto_name? boolean
---@field icon? string
---@field buf integer
---@field job integer
---@field exited boolean
---@field status? integer
```

Operations return `nil, error` on failure rather than notifying. Interactive
commands and UI actions display errors to the user.

**Create a named session and handle errors:**

```lua
local terminaut = require("terminaut")

local id, err = terminaut.create({ "bash", "-l" }, {
  name = "Project",
  cwd = vim.fn.getcwd(),
  auto_close = false,
})

if not id then
  vim.notify(err, vim.log.levels.ERROR)
  return
end
```

</details>
