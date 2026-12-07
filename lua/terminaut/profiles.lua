local M = {}

---@param shell terminaut.Command
---@return string?
local function shell_executable(shell)
  if type(shell) == "table" then
    return shell[1]
  end
  if type(shell) ~= "string" then
    return nil
  end
  return shell:match("^%s*['\"]([^'\"]+)['\"]") or shell:match("^%s*(%S+)")
end

local function git_bash_paths()
  local git_dirs = {}
  local git_exe = vim.fn.exepath("git.exe")
  if git_exe ~= "" then
    git_dirs[#git_dirs + 1] = vim.fn.fnamemodify(git_exe, ":h:h:h")
  end
  for _, key in ipairs({ "ProgramW6432", "ProgramFiles", "ProgramFiles(x86)" }) do
    if vim.env[key] then
      git_dirs[#git_dirs + 1] = vim.env[key]
    end
  end
  if vim.env.LOCALAPPDATA then
    git_dirs[#git_dirs + 1] = vim.env.LOCALAPPDATA .. "\\Program"
  end

  local paths = {}
  for _, dir in ipairs(git_dirs) do
    paths[#paths + 1] = dir .. "\\Git\\bin\\bash.exe"
    paths[#paths + 1] = dir .. "\\Git\\usr\\bin\\bash.exe"
    paths[#paths + 1] = dir .. "\\usr\\bin\\bash.exe"
  end
  if vim.env.USERPROFILE then
    paths[#paths + 1] = vim.env.USERPROFILE .. "\\scoop\\apps\\git\\current\\bin\\bash.exe"
    paths[#paths + 1] = vim.env.USERPROFILE .. "\\scoop\\apps\\git-with-openssh\\current\\bin\\bash.exe"
  end
  return paths
end

---@param shell terminaut.Command
---@return string?
local function default_shell_icon(shell)
  local executable = shell_executable(shell)
  if executable and require("terminaut.processes").is_windows() then
    local resolved = executable
    if not executable:find("[/\\]") then
      resolved = vim.fn.exepath(executable)
    end
    if resolved ~= "" then
      local normalized = vim.fn.fnamemodify(resolved, ":p"):gsub("\\", "/"):lower()
      for _, path in ipairs(git_bash_paths()) do
        if normalized == vim.fn.fnamemodify(path, ":p"):gsub("\\", "/"):lower() then
          return ""
        end
      end
    end
  end
  local name = vim.fn.fnamemodify(executable or "", ":t"):lower():gsub("%.exe$", "")
  return ({
    bash = "",
    fish = "",
    zsh = "",
    pwsh = "",
    powershell = "",
    tmux = "",
    cmd = "",
  })[name]
end

M.shell_executable = shell_executable
M.default_shell_icon = default_shell_icon

---@param profiles terminaut.ShellProfile[]
---@param by_name table<string, integer>
---@param name string
---@param cmd terminaut.Command
---@param opts? terminaut.ShellProfile
local function add(profiles, by_name, name, cmd, opts)
  opts = opts or {}
  local command
  if type(cmd) == "table" then
    command = vim.deepcopy(cmd)
  else
    command = { cmd }
  end
  local profile = { name = name, cmd = command }
  if opts.icon then
    profile.icon = opts.icon
  end
  if opts.env then
    profile.env = vim.deepcopy(opts.env)
  end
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

local function unix_profiles()
  local profiles, by_name = {}, {}
  local login = require("terminaut.processes").is_mac() and { "-l" } or {}
  local candidates = {
    { name = "bash", path = "bash", args = login, icon = "" },
    { name = "zsh", path = "zsh", args = login, icon = "" },
    { name = "fish", path = "fish", args = login, icon = "" },
    { name = "pwsh", path = "pwsh", icon = "" },
  }
  if not vim.env.TMUX or vim.env.TMUX == "" then
    candidates[#candidates + 1] = { name = "tmux", path = "tmux", icon = "" }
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

  local function add_first(name, paths, args, icon)
    for _, path in ipairs(paths) do
      if exists(path) then
        local cmd = { path }
        vim.list_extend(cmd, args or {})
        add(profiles, by_name, name, cmd, { icon = icon })
        return path
      end
    end
  end

  local pwsh_paths = {}
  local function add_pwsh_versions(program_files, preview)
    if not program_files then
      return
    end
    local root = program_files .. "\\PowerShell"
    local ok, entries = pcall(vim.fn.readdir, root)
    if not ok then
      return
    end
    local versions = {}
    for _, entry in ipairs(entries) do
      local version_name = preview and entry:match("^(%d+)%-preview$") or entry:match("^(%d+)$")
      local version = tonumber(version_name)
      if version then
        versions[#versions + 1] = { entry = entry, version = version }
      end
    end
    table.sort(versions, function(a, b)
      return a.version > b.version
    end)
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
  pwsh_paths[#pwsh_paths + 1] = sysdir .. "\\WindowsPowerShell\\v1.0\\powershell.exe"
  add_first("PowerShell", pwsh_paths, nil, "")

  add_first("Git Bash", git_bash_paths(), { "--login", "-i" }, "")

  add_first("Command Prompt", { sysdir .. "\\cmd.exe", windir .. "\\System32\\cmd.exe" }, nil, "")

  return profiles
end

local function add_wsl_profiles(profiles, by_name, done)
  local windir = vim.env.windir or "C:\\Windows"
  local sysdir = windir .. "\\" .. (vim.env.PROCESSOR_ARCHITEW6432 and "Sysnative" or "System32")
  local wsl = sysdir .. "\\wsl.exe"
  if vim.fn.filereadable(wsl) ~= 1 then
    done()
    return
  end
  local ok = pcall(
    vim.system,
    { wsl, "-l", "-q" },
    {
      env = { WSL_UTF8 = "0" },
      text = false,
      timeout = 1000,
    },
    vim.schedule_wrap(function(result)
      if result.code == 0 and result.stdout then
        local output = (vim.iconv(result.stdout, "utf-16le", "utf-8") or ""):gsub("^\239\187\191", "")
        for line in output:gmatch("[^\r\n]+") do
          local distro = vim.trim(line)
          if distro ~= "" and not distro:lower():match("^docker%-desktop") then
            local lower = distro:lower()
            local icon = lower:find("ubuntu", 1, true) and "" or lower:find("debian", 1, true) and "" or ""
            add(profiles, by_name, distro .. " (WSL)", { wsl, "-d", distro }, { icon = icon })
          end
        end
      end
      done()
    end)
  )
  if not ok then
    done()
  end
end

---@param callback fun(profiles: terminaut.ShellProfile[])
function M.shell_profiles(callback)
  local config = require("terminaut.config").opts
  local profiles, by_name = {}, {}
  local windows = require("terminaut.processes").is_windows()
  local detected = windows and win_profiles() or unix_profiles()
  for _, profile in ipairs(detected) do
    add(profiles, by_name, profile.name, profile.cmd, profile)
  end
  local function finish()
    for _, profile in ipairs(config.profiles or {}) do
      local cmd = profile.cmd or profile.path
      if cmd then
        local command = type(cmd) == "table" and vim.deepcopy(cmd) or { cmd }
        vim.list_extend(command, profile.args or {})
        add(profiles, by_name, profile.name, command, profile)
      end
    end
    callback(profiles)
  end
  if windows then
    add_wsl_profiles(profiles, by_name, finish)
  else
    finish()
  end
end

return M
