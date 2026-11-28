# 🚀 `terminaut.nvim`

A small terminal manager for Neovim. Keep terminals in a split, switch between them from a sidebar, and launch the shell profile you need.

## ✨ Features

| Feature | Description |
| ------- | ----------- |
| Split terminal panel | Create and reuse terminal buffers in a configurable-height split. |
| Terminal sidebar | Browse named terminals; single-click to focus a row, double-click or press `<CR>` to open it. |
| Shell profiles | Pick an available shell from the winbar or add your own profiles. |
| Terminal controls | Create, select, rename, move, hide, show, toggle, and close terminals. |
| Configurable behavior | Control insert mode, auto-close, sidebar placement, and keymaps. |

## ⚡ Requirements

- **Neovim** >= 0.10
- No required plugin dependencies
- A [Nerd Font](https://www.nerdfonts.com/) is recommended for the terminal icons

## 📦 Installation

### [lazy.nvim](https://github.com/folke/lazy.nvim)

```lua
{
  "alexnole/terminaut.nvim",
  opts = {},
}
```

## 🚀 Usage

Use `:Terminaut` to toggle the panel, or pass an action:

| Command | Action |
| ------- | ------ |
| `:Terminaut new` | Create a terminal using the default shell. |
| `:Terminaut show` / `hide` / `toggle` | Show or hide the panel. |
| `:Terminaut select {id}` | Open a terminal by ID. |
| `:Terminaut rename [id] {name}` | Rename a terminal; omit `id` to rename the current one. |
| `:Terminaut close [id]` | Close a terminal; omit `id` to close the current one. |
| `:Terminaut move {position}` | Move the current terminal in the sidebar. |
| `:Terminaut move {id} {position}` | Move a specific terminal. |

When one terminal is open, its winbar has a `+` button. **Left-click** it to create a terminal with the default shell; **right-click** it to choose a profile. In the sidebar, click a row to focus and highlight it, then double-click or press `<CR>` to open that terminal.

Default terminal mappings:

| Key | Action |
| --- | ------ |
| `<Esc>` twice | Leave terminal mode. |
| `q` | Hide the terminal panel. |
| `gf` | Open the file under the cursor. |

## ⚙️ Configuration

Pass options to `setup()` through your plugin manager's `opts`, or call it directly:

```lua
require("terminaut").setup({
  height = 15,
  auto_insert = true,
  auto_close = false,
  sidebar = {
    position = "right", -- "left" or "right"
    width = 24,
  },
  shell = {
    -- Used for new terminals; defaults to vim.o.shell.
    default = { "zsh" },
    detect = true,
    profiles = {
      { name = "Fish", cmd = { "fish" } },
      { name = "Bash login", cmd = { "bash", "-l" } },
      { name = "Custom", path = "bash", args = { "-l" }, env = { FOO = "bar" } },
    },
  },
})
```

<details>
<summary>Default options</summary>

```lua
{
  height = 15,
  auto_insert = true,
  auto_close = false,
  sidebar = { position = "right", width = 24 },
  shell = { detect = true, profiles = {} },
  keys = {
    term_normal = {
      "<Esc>", "term_normal", mode = "t", expr = true,
      desc = "Double escape to normal mode",
    },
    q = "hide",
    gf = "open_file",
  },
}
```

</details>

### Shell profiles

The picker offers built-in profiles when their executables are available, followed by custom profiles.

- **Linux**: `bash`, `zsh`, `fish`, `pwsh`, and `tmux` (unless Terminaut is already running inside tmux).
- **macOS**: the same profiles; `bash`, `zsh`, and `fish` launch as login shells.
- **Windows**: PowerShell, Windows PowerShell, Git Bash, Command Prompt, and installed WSL distributions. Docker Desktop's internal WSL distributions are omitted.

Set `detect = false` to show only custom profiles. A profile can use `cmd` or `path`; both accept a command string or an argument list. Use `args` and `env` for additional arguments and environment variables.

## 🧰 Lua API

```lua
local terminaut = require("terminaut")

local id = terminaut.create({ "bash", "-l" }, { name = "Project shell", cwd = vim.fn.getcwd() })
terminaut.select(id)
```

The module also provides `show()`, `hide()`, `toggle()`, `focus()`, `rename()`, `close()`, `move()`, `list()`, and `current()`.
