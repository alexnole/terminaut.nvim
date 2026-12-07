# 🖥️ `terminaut.nvim`

A terminal manager for Neovim. Create terminals in a split, switch between them from a sidebar, and launch detected or custom shell profiles.

## ✨ Features

- **Terminal panel**: Keep multiple terminal buffers in a configurable split.
- **Sidebar**: Browse, select, rename, reorder, and close terminals.
- **Shell profiles**: Pick from available shells or add custom profiles.
- **Terminal keymaps**: Configure buffer-local mappings or add custom actions.

## 📋 Requirements

- Neovim >= 0.11.0
- A [Nerd Font](https://www.nerdfonts.com/) is recommended for terminal icons.

## 📦 Installation

Install with your favorite plugin manager. With [lazy.nvim](https://github.com/folke/lazy.nvim):

```lua
{
  "alexnole/terminaut.nvim",
  opts = {},
}
```

## 🚀 Usage

Use `:Terminaut` to toggle the terminal panel. It restores the last selected
terminal when shown again. You can also run an explicit action:

- `:Terminaut new` — create a terminal.
- `:Terminaut show`, `:Terminaut hide`, `:Terminaut toggle` — control the panel.
- `:Terminaut select {id}` — select a terminal by ID.
- `:Terminaut rename [id] {name}` — rename a terminal.
- `:Terminaut close [id]` — close a terminal.
- `:Terminaut move {position}` or `:Terminaut move {id} {position}` — reorder terminals.

When one terminal is open, click `+` in its winbar to create a terminal with
`shell`; right-click to choose a profile. In the sidebar, click a row to focus
it, then double-click or press `<CR>` to select it.

Terminals created without an explicit `name` follow the foreground process on
Linux and macOS, then return to the shell name. On Windows, the name is
estimated from the process tree and may reflect a background process. Explicit
names are unchanged.

Default terminal mappings:

- `<Esc>` twice: leave terminal mode.
- `q`: hide the terminal panel.
- `gf`: open the file under the cursor.

Sidebar mappings:

- `a`: create a terminal with `shell`.
- `A`: choose a shell profile.
- `r`: rename the selected terminal.
- `d`: close the selected terminal.
- `<CR>`: select the terminal under the cursor.

## ⚙️ Configuration

Configure the plugin with `require("terminaut").setup({ ... })`:

```lua
require("terminaut").setup({
  shell = { "zsh", "-l" },
  profiles = {
    { name = "Fish", cmd = { "fish" }, icon = "" },
    { name = "Bash login", cmd = { "bash", "-l" }, icon = "" },
  },
  keys = {
    hide = { "<leader>q", "hide", mode = "n" },
    open_file = false,
    custom = {
      "<F7>",
      function(ctx)
        print(("Terminal %d"):format(ctx.id))
      end,
      mode = "n",
      desc = "Show terminal ID",
    },
  },
})
```

`setup()` returns `true` when the configuration is valid. On invalid options it
returns `nil, error` and leaves the previous configuration unchanged; it does
not notify. Interactive commands and UI actions display errors to the user.

Each profile may set `icon` to a Nerd Font glyph shown beside its terminal in
the sidebar. Omit it to use the default terminal icon.

<details>
  <summary>Default Options</summary>

```lua
---@class terminaut.Config
local defaults = {
  height = 15, -- height of the terminal panel
  start_insert = true, -- enter terminal mode when creating a terminal
  auto_insert = true, -- enter terminal mode when focusing an existing terminal
  auto_close = true, -- close the terminal when its process exits
  sidebar = {
    position = "right", -- "left" or "right"
    width = 24,
  },
  shell = vim.o.shell, -- command used for new terminals
  profiles = {}, -- custom profiles added to detected profiles
  keys = {
    -- Mapping values are { key, action, ...keymap_opts }.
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

</details>

### Configuration options

- `shell`: command used for new terminals. Accepts a string or an argument list; defaults to `vim.o.shell`.
- `profiles`: custom profiles appended to detected profiles. A profile uses `cmd`, or `path` with optional `args` and `env`. A custom profile with the same name replaces the detected profile.
- `height`: terminal panel height.
- `start_insert`: enter terminal mode when creating a terminal.
- `auto_insert`: enter terminal mode when focusing an existing terminal.
- `auto_close`: close a terminal when its process exits.
- `sidebar.position`: place the sidebar on the `"left"` or `"right"`.
- `sidebar.width`: sidebar width in columns.
- `keys`: named mappings for terminal buffers. Set a mapping to `false` to disable it. Actions are `term_normal`, `hide`, `open_file`, or a callback receiving `{ id, buf }`.

A string command runs through the user's shell; an argument list runs the
executable directly. Terminaut keeps these forms distinct when matching
terminal identities.

These options also accept per-terminal overrides:

```lua
require("terminaut").create(nil, {
  start_insert = false,
  auto_insert = true,
  auto_close = false,
})
```

Per-terminal options are resolved when the terminal is created. Later calls to
`setup()` affect new terminals, not sessions that are already running.

### Shell profiles

The profile picker always includes available built-in profiles, followed by entries in `profiles`:

- **Linux**: `bash`, `zsh`, `fish`, `pwsh`, and `tmux` (unless Terminaut is already running inside tmux).
- **macOS**: the same profiles; `bash`, `zsh`, and `fish` launch as login shells.
- **Windows**: PowerShell (PowerShell 7 when available, otherwise Windows PowerShell), Git Bash, Command Prompt, and installed WSL distributions. Docker Desktop's internal WSL distributions are omitted.

## 🧰 Lua API

```lua
local terminaut = require("terminaut")

local id = terminaut.create({ "bash", "-l" }, {
  name = "Project shell",
  cwd = vim.fn.getcwd(),
})
terminaut.select(id)
```

The module also provides `show()`, `hide()`, `toggle()`, `focus()`, `rename()`, `close()`, `move()`, `list()`, and `current()`.
Lua API operations return their result on success and `nil, error` on failure.
`list()` returns snapshots; changing a returned table does not change plugin state.

With no arguments, `toggle()` hides or shows the panel while preserving the last
selected terminal. `focus()` focuses that terminal, or hides the panel if it
already has focus. Both create a terminal if none exists. When called with
`cmd` and `opts`, `toggle()` and `focus()` find a terminal by its command,
working directory, environment, and count instead.
