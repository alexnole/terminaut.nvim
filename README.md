# Terminaut

## Shell profiles

The right-click picker follows VS Code's built-in quick-launch profiles and
shows only profiles whose executables are available.

- **Linux**: bash, zsh, fish, tmux and pwsh.
- **macOS**: the same profiles; bash, zsh and fish launch as login shells.
- **Windows**: PowerShell, Windows PowerShell, Git Bash and Command Prompt.
  Git Bash uses `--login -i`. WSL distributions are also offered when available,
  except Docker Desktop's internal distributions.

Like VS Code, the picker is not a dump of `/etc/shells`: it contains built-in
quick-launch profiles and user-configured profiles. Unix discovery checks
whether each built-in command is available in `PATH`. Windows checks the
platform's known installation locations.

### Configuring profiles

```lua
require("terminaut").setup({
  shell = {
    -- Used for new terminals unless a command is supplied.
    -- If omitted, Neovim's 'shell' option is used.
    default = { "zsh" },
    detect = true,
    profiles = {
      { name = "Fish", cmd = { "fish" } },
      { name = "Bash login", cmd = { "bash", "-l" } },
      -- Profiles can also specify args and env separately:
      { name = "Custom", path = { "bash" }, args = { "-l" }, env = { FOO = "bar" } },
    },
  },
})
```

### Usage

Left-click the winbar `+` to open the default shell. Right-click it to
choose a profile using `vim.ui.select`. Custom profiles are listed after
built-in profiles. Set `detect = false` to show only custom profiles.
