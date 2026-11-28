local M = {}

local function add(profiles, by_name, name, cmd, opts)
  opts = opts or {}
  local profile = { name = name, cmd = vim.deepcopy(cmd) }
  if opts.env then profile.env = vim.deepcopy(opts.env) end
  if opts.unsafe then profile.unsafe = true end
  local index = by_name[name]
  if index then
    profiles[index] = profile
  else
    by_name[name] = #profiles + 1
    profiles[#profiles + 1] = profile
  end
end

local function add_path_profiles(profiles, by_name, candidates)
  for _, candidate in ipairs(candidates) do
    local path = vim.fn.exepath(candidate.path)
    if path ~= "" then
      local cmd = { path }
      vim.list_extend(cmd, candidate.args or {})
      add(profiles, by_name, candidate.name, cmd, candidate)
    end
  end
end

-- These are VS Code's built-in quick-launch profiles for Linux and macOS.
local function unix_profiles()
  local profiles, by_name = {}, {}
  local login = vim.fn.has("mac") == 1 and { "-l" } or {}
  local candidates = {
    { name = "bash", path = "bash", args = login },
    { name = "zsh", path = "zsh", args = login },
    { name = "fish", path = "fish", args = login },
    { name = "pwsh", path = "pwsh" },
  }
  if not vim.env.TMUX or vim.env.TMUX == "" then
    candidates[#candidates + 1] = { name = "tmux", path = "tmux" }
  end
  add_path_profiles(profiles, by_name, candidates)
  return profiles
end

local function win_profiles()
  local profiles, by_name = {}, {}
  local windir = vim.env.windir or "C:\\Windows"
  local sysdir = windir .. "\\" .. (vim.env.PROCESSOR_ARCHITEW6432 and "Sysnative" or "System32")

  local function exists(path)
    return path and vim.fn.filereadable(path) == 1
  end

  local function add_first(name, paths, args)
    for _, path in ipairs(paths) do
      if exists(path) then
        local cmd = { path }
        vim.list_extend(cmd, args or {})
        add(profiles, by_name, name, cmd)
        return path
      end
    end
  end

  -- Keep the built-in profile ordering from VS Code.
  local pwsh_paths = {}
  local function add_pwsh_versions(program_files, preview)
    if not program_files then return end
    local root = program_files .. "\\PowerShell"
    local ok, entries = pcall(vim.fn.readdir, root)
    if not ok then return end
    local versions = {}
    for _, entry in ipairs(entries) do
      local version_name = preview and entry:match("^(%d+)%-preview$") or entry:match("^(%d+)$")
      local version = tonumber(version_name)
      if version then versions[#versions + 1] = { entry = entry, version = version } end
    end
    table.sort(versions, function(a, b) return a.version > b.version end)
    for _, item in ipairs(versions) do
      pwsh_paths[#pwsh_paths + 1] = root .. "\\" .. item.entry .. "\\pwsh.exe"
    end
  end
  add_pwsh_versions(vim.env.ProgramFiles)
  if vim.env.PROCESSOR_ARCHITECTURE == "AMD64" then
    add_pwsh_versions(vim.env["ProgramFiles(x86)"])
  elseif vim.env.PROCESSOR_ARCHITEW6432 == "AMD64" then
    add_pwsh_versions(vim.env.ProgramW6432)
  end

  local localapp = vim.env.LOCALAPPDATA
  if localapp then
    local root = localapp .. "\\Microsoft\\WindowsApps"
    local ok, entries = pcall(vim.fn.readdir, root)
    if ok then
      for _, entry in ipairs(entries) do
        if entry:match("^Microsoft%.PowerShell_[^P]") then
          pwsh_paths[#pwsh_paths + 1] = root .. "\\" .. entry .. "\\pwsh.exe"
          break
        end
      end
    end
  end
  local home = vim.env.USERPROFILE
  if home then
    pwsh_paths[#pwsh_paths + 1] = home .. "\\.dotnet\\tools\\pwsh.exe"
    pwsh_paths[#pwsh_paths + 1] = home .. "\\scoop\\apps\\pwsh\\current\\pwsh.exe"
  end
  local preview_paths = {}
  if vim.env.ProgramFiles then
    local root = vim.env.ProgramFiles .. "\\PowerShell"
    local ok, entries = pcall(vim.fn.readdir, root)
    if ok then
      for _, entry in ipairs(entries) do
        if entry:match("^%d+%-preview$") then
          preview_paths[#preview_paths + 1] = root .. "\\" .. entry .. "\\pwsh.exe"
        end
      end
    end
  end
  if localapp then
    local root = localapp .. "\\Microsoft\\WindowsApps"
    local ok, entries = pcall(vim.fn.readdir, root)
    if ok then
      for _, entry in ipairs(entries) do
        if entry:match("^Microsoft%.PowerShellPreview_") then
          preview_paths[#preview_paths + 1] = root .. "\\" .. entry .. "\\pwsh.exe"
        end
      end
    end
  end
  if home then
    preview_paths[#preview_paths + 1] = home .. "\\scoop\\apps\\pwsh-preview\\current\\pwsh.exe"
  end
  vim.list_extend(pwsh_paths, preview_paths)
  add_first("PowerShell", pwsh_paths)

  -- Windows PowerShell is a separate built-in profile.
  local windows_ps = sysdir .. "\\WindowsPowerShell\\v1.0\\powershell.exe"
  add_first("Windows PowerShell", { windows_ps })

  -- Find Git Bash from Git on PATH and VS Code's common install locations.
  local git_dirs = {}
  local git_exe = vim.fn.exepath("git.exe")
  if git_exe ~= "" then git_dirs[#git_dirs + 1] = vim.fn.fnamemodify(git_exe, ":h:h:h") end
  for _, key in ipairs({ "ProgramW6432", "ProgramFiles", "ProgramFiles(x86)" }) do
    if vim.env[key] then git_dirs[#git_dirs + 1] = vim.env[key] end
  end
  if localapp then git_dirs[#git_dirs + 1] = localapp .. "\\Program" end

  local bash_paths = {}
  for _, dir in ipairs(git_dirs) do
    bash_paths[#bash_paths + 1] = dir .. "\\Git\\bin\\bash.exe"
    bash_paths[#bash_paths + 1] = dir .. "\\Git\\usr\\bin\\bash.exe"
    bash_paths[#bash_paths + 1] = dir .. "\\usr\\bin\\bash.exe"
  end
  if home then
    bash_paths[#bash_paths + 1] = home .. "\\scoop\\apps\\git\\current\\bin\\bash.exe"
    bash_paths[#bash_paths + 1] = home .. "\\scoop\\apps\\git-with-openssh\\current\\bin\\bash.exe"
  end
  add_first("Git Bash", bash_paths, { "--login", "-i" })

  add_first("Command Prompt", { sysdir .. "\\cmd.exe", windir .. "\\System32\\cmd.exe" })

  -- WSL profiles are detected separately by VS Code and exclude Docker's
  -- internal distributions. Keep discovery bounded to avoid delaying the UI.
  local wsl = sysdir .. "\\wsl.exe"
  if exists(wsl) then
    local ok, result = pcall(function()
      return vim.system({ wsl, "-l", "-q" }, {
        env = { WSL_UTF8 = "0" },
        text = false,
      }):wait(1000)
    end)
    if ok and result and result.code == 0 and result.stdout then
      local output = vim.iconv(result.stdout, "utf-16le", "utf-8") or ""
      output = output:gsub("^\239\187\191", "")
      for line in output:gmatch("[^\r\n]+") do
        local distro = vim.trim(line)
        if distro ~= "" and not distro:lower():match("^docker%-desktop") then
          add(profiles, by_name, distro .. " (WSL)", { wsl, "-d", distro })
        end
      end
    end
  end

  return profiles
end

function M.list()
  local config = require("terminaut.config").opts.shell
  local profiles, by_name = {}, {}
  if config.detect then
    local detected = vim.fn.has("win32") == 1 and win_profiles() or unix_profiles()
    for _, profile in ipairs(detected) do
      add(profiles, by_name, profile.name, profile.cmd, profile)
    end
  end
  for _, profile in ipairs(config.profiles or {}) do
    local cmd = profile.cmd or profile.path
    if cmd then
      local command = type(cmd) == "table" and vim.deepcopy(cmd) or { cmd }
      vim.list_extend(command, profile.args or {})
      add(profiles, by_name, profile.name, command, profile)
    end
  end
  return profiles
end

return M
