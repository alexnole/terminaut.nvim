# 🖥️ terminaut.nvim

Keep terminal sessions close without tying them to a single split. Terminaut
provides a persistent panel for shells and project commands.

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

Run `:Terminaut` to show or hide the panel. Terminals keep running while hidden.

With one terminal, click `+` in the winbar to create another or right-click it
to pick a shell. With multiple terminals, select one from the sidebar with
`<CR>` or a double-click.

### Commands

| Command | Action |
| --- | --- |
| `:Terminaut` | Toggle the panel. |
| `:Terminaut new` | Create a terminal with the configured shell. |
| `:Terminaut show`, `hide`, `toggle` | Control the panel. |
| `:Terminaut layout [horizontal\|float\|cycle]` | Change or cycle the layout. |
| `:Terminaut sidebar [left\|right\|cycle]` | Set or cycle the sidebar position. |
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

Sidebar keys: `a` (new), `A` (pick shell), `r` (rename), `d` (close), and
`<CR>` (select). Closing prompts if a child process is running or cannot be
checked.

## ⚙️ Configuration

Call `require("terminaut").setup(opts)` during startup.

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

Set `layout = "float"` for a centered floating window. Float dimensions below
`1` are proportions; values of `1` or greater are cell sizes. The sidebar is
shown only when multiple terminals are open and follows `sidebar.position`.

`setup()` merges options with the defaults. It returns `true` or `nil, error`;
invalid options leave the previous configuration unchanged.

Use `set_layout("horizontal"|"float")` and
`set_sidebar_position("left"|"right")` to change the visible panel immediately.
`cycle_layout()` and `cycle_sidebar_position()` switch between the available
choices.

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

The picker combines installed built-in shells with configured profiles.
Unavailable shells are skipped; custom profiles replace entries with the same
name.

| Platform | Detected profiles |
| --- | --- |
| Linux | `bash`, `zsh`, `fish`, `pwsh`, and `tmux` (unless already inside tmux). |
| macOS | The same shells; `bash`, `zsh`, and `fish` start as login shells. |
| Windows | PowerShell 7 when available, otherwise Windows PowerShell; Git Bash, Command Prompt, and installed WSL distributions. Docker Desktop's internal WSL distributions are excluded. |

Profiles accept `cmd` or `path`, plus optional `args`, `env`, and `icon`.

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

Process names follow the foreground process on Linux and macOS. On Windows they
come from the process tree and may name a background process.

</details>

<details>
<summary>Per-terminal Options</summary>

`create()`, `toggle()`, and `focus()` accept `terminaut.CreateOpts`.
Per-terminal `start_insert`, `auto_insert`, and `auto_close` override the
defaults and are captured when the terminal is created.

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

Focus the project shell, creating it if needed:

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
| `setup(opts?)` | `true` or `nil, error` |
| `create(cmd?, opts?)` | `id` or `nil, error` |
| `show()` / `hide()` | `true` or `nil, error` |
| `toggle(cmd?, opts?)` / `focus(cmd?, opts?)` | `true` or `nil, error` |
| `select(id)` / `close(id)` | `id: integer`; `true` or `nil, error` |
| `rename(id, name)` | `id: integer`, `name: string`; `true` or `nil, error` |
| `move(id, position)` | `id: integer`, `position: integer`; `true` or `nil, error` |
| `set_layout(layout)` / `cycle_layout()` | `true` or `nil, error` |
| `set_sidebar_position(position?)` / `cycle_sidebar_position()` | `true` or `nil, error` |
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

`list()` returns snapshots; editing them does not change state:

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

API operations return `nil, error` on failure. Commands and UI actions display
errors.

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
