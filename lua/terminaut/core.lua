local M = {}

---@type table<integer, terminaut.Terminal>
local terminals = {}
---@type integer[]
local order = {}
---@type table<integer, terminaut.TerminalIdentity>
local identities = {}
---@type table<integer, boolean?>
local start_insert_overrides = {}
---@type table<integer, boolean?>
local auto_insert_overrides = {}
local next_id = 0
local process_name_timer
local process_name_update_scheduled = false
local process_name_query_running = false
---@type fun(event: terminaut.TerminalEvent)
local on_change = function(_) end
local remove
---@type integer?
M.current = nil

---@param callback fun(event: terminaut.TerminalEvent)
function M.on_change(callback)
  on_change = callback
end

local function refresh()
  on_change("changed")
end

local function stop_process_name_timer_if_idle()
  if process_name_timer then
    for _, id in ipairs(order) do
      local terminal = terminals[id]
      if terminal and terminal.auto_name and not terminal.exited then
        return
      end
    end
    process_name_timer:stop()
    process_name_timer:close()
    process_name_timer = nil
  end
end

local function update_process_names()
  local Util = require("terminaut.util")
  if Util.is_mac() or Util.is_windows() then
    if process_name_query_running then
      return
    end
    local active, by_pid = {}, {}
    for _, id in ipairs(order) do
      local terminal = terminals[id]
      if terminal and terminal.auto_name and not terminal.exited then
        local ok, pid = pcall(vim.fn.jobpid, terminal.job)
        if ok and pid and pid > 0 then
          active[#active + 1] = terminal
          by_pid[pid] = terminal
        end
      end
    end
    if #active == 0 then
      stop_process_name_timer_if_idle()
      return
    end
    process_name_query_running = true
    local query = Util.is_mac() and Util.macos_foreground_process_names or Util.windows_foreground_process_names
    query(active, function(names)
      vim.schedule(function()
        process_name_query_running = false
        local changed = false
        for pid, terminal in pairs(by_pid) do
          if terminals[terminal.id] == terminal and terminal.auto_name and not terminal.exited then
            local name = names[pid] or terminal.default_name
            if name and name ~= terminal.name then
              terminal.name = name
              changed = true
            end
          end
        end
        if changed then
          refresh()
        end
        stop_process_name_timer_if_idle()
      end)
    end)
    return
  end
  local changed = false
  for _, id in ipairs(order) do
    local terminal = terminals[id]
    if terminal and terminal.auto_name and not terminal.exited then
      local name = Util.foreground_process_name(terminal) or terminal.default_name
      if name and name ~= terminal.name then
        terminal.name = name
        changed = true
      end
    end
  end
  if changed then
    refresh()
  end
  stop_process_name_timer_if_idle()
end

local function start_process_name_timer()
  local Util = require("terminaut.util")
  if not Util.is_linux() and not Util.is_mac() and not Util.is_windows() then
    return
  end
  if not process_name_timer then
    process_name_timer = vim.uv.new_timer()
  end
  if process_name_timer:is_active() then
    return
  end
  process_name_timer:start(0, Util.is_windows() and 1000 or 200, function()
    if process_name_update_scheduled then
      return
    end
    process_name_update_scheduled = true
    vim.schedule(function()
      process_name_update_scheduled = false
      update_process_names()
    end)
  end)
end

---@param id integer
---@return string
local function unknown_terminal(id)
  return ("unknown terminal id %s"):format(tostring(id))
end

local function index_of(id)
  for i, value in ipairs(order) do
    if value == id then
      return i
    end
  end
end

local function valid_name(name)
  if type(name) ~= "string" or not name:match("%S") then
    return nil, "name must not be empty"
  end
  if name:find("[\r\n]") then
    return nil, "name must be a single line"
  end
  return true
end

---@param terminal terminaut.Terminal
local function delete_buffer(terminal)
  if vim.api.nvim_buf_is_valid(terminal.buf) then
    vim.api.nvim_buf_delete(terminal.buf, { force = true })
  end
end

---@return terminaut.Terminal[]
function M.list()
  local ret = {}
  for _, id in ipairs(order) do
    ret[#ret + 1] = vim.deepcopy(terminals[id])
  end
  return ret
end

---@param id integer
---@return terminaut.Terminal?
function M.get(id)
  return terminals[id]
end

---@param id integer
---@return boolean
function M.has_child_process(id)
  return require("terminaut.util").has_child_process(terminals[id])
end

---@param id integer
---@return boolean
function M.auto_insert_enabled(id)
  local enabled = auto_insert_overrides[id]
  if enabled == nil then
    return require("terminaut.config").opts.auto_insert
  end
  return enabled
end

---@param id integer
---@return boolean
function M.start_insert_enabled(id)
  local enabled = start_insert_overrides[id]
  if enabled == nil then
    return require("terminaut.config").opts.start_insert
  end
  return enabled
end

---@param cmd? terminaut.Command
---@param opts? terminaut.CreateOpts
local function identity(cmd, opts)
  opts = opts or {}
  return {
    cmd = type(cmd) == "table" and vim.deepcopy(cmd) or { cmd },
    cwd = opts.cwd or vim.fn.getcwd(0),
    env = vim.deepcopy(opts.env),
    count = opts.count or vim.v.count1,
  }
end

---@param cmd? terminaut.Command
---@param opts? terminaut.CreateOpts
---@return terminaut.Terminal?
function M.find(cmd, opts)
  local wanted = identity(cmd, opts)
  for _, id in ipairs(order) do
    if vim.deep_equal(identities[id], wanted) then
      return terminals[id]
    end
  end
end

---@param terminal terminaut.Terminal
---@param win integer
---@param enabled boolean
local function schedule_insert(terminal, win, enabled)
  vim.schedule(function()
    if
      enabled
      and terminals[terminal.id] == terminal
      and not terminal.exited
      and vim.api.nvim_get_current_win() == win
      and vim.api.nvim_get_current_buf() == terminal.buf
      and vim.api.nvim_get_mode().mode:sub(1, 1) == "n"
    then
      vim.cmd.startinsert()
    end
  end)
end

---@param terminal terminaut.Terminal
local function setup_autoinsert(terminal)
  vim.api.nvim_create_autocmd({ "BufEnter", "WinEnter" }, {
    buffer = terminal.buf,
    callback = function()
      local enabled
      if terminal.initializing then
        enabled = M.start_insert_enabled(terminal.id)
      else
        enabled = M.auto_insert_enabled(terminal.id)
      end
      schedule_insert(terminal, vim.api.nvim_get_current_win(), enabled)
    end,
  })
end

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

local function default_shell_icon(shell)
  local executable = shell_executable(shell)
  if executable and require("terminaut.util").is_windows() then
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

---@param terminal terminaut.Terminal
---@param previous? integer
local function rollback(terminal, previous)
  remove(terminal.id)
  M.current = previous
  if terminal.job > 0 then
    pcall(vim.fn.jobstop, terminal.job)
  end
  delete_buffer(terminal)
end

---@param terminal terminaut.Terminal
---@param auto_close boolean
---@param status integer
local function handle_exit(terminal, auto_close, status)
  if not terminals[terminal.id] then
    return
  end
  terminal.exited = true
  terminal.status = status
  if terminal.auto_name and terminal.default_name then
    terminal.name = terminal.default_name
  end
  stop_process_name_timer_if_idle()
  if auto_close then
    M.close(terminal.id)
    return
  end
  refresh()
end

---@param cmd? terminaut.Command
---@param opts? terminaut.CreateOpts
---@return integer? id
---@return string? err
function M.create(cmd, opts)
  local Config = require("terminaut.config")
  opts = vim.deepcopy(opts or {})
  if cmd == nil and opts.icon == nil then
    opts.icon = default_shell_icon(Config.opts.shell)
  end
  local leaving_terminal = vim.api.nvim_get_mode().mode == "t"
  local key = identity(cmd, opts)
  if opts.auto_close == nil then
    opts.auto_close = Config.opts.auto_close
  end
  if opts.start_insert == nil then
    opts.start_insert = Config.opts.start_insert
  end
  local id = next_id + 1
  local name = opts.name
  if name == nil then
    local shell_command = cmd or Config.opts.shell
    local executable = shell_executable(shell_command)
    name = vim.fn.fnamemodify(executable or "", ":t")
  end
  local valid, err = valid_name(name)
  if not valid then
    return nil, err
  end
  next_id = id
  local previous = M.current
  local buf = vim.api.nvim_create_buf(false, true)
  vim.bo[buf].bufhidden = "hide"
  local terminal = {
    id = id,
    name = name,
    default_name = name,
    auto_name = opts.name == nil,
    icon = opts.icon,
    buf = buf,
    job = 0,
    exited = false,
    initializing = true,
  }
  terminals[id] = terminal
  identities[id] = key
  start_insert_overrides[id] = opts.start_insert
  auto_insert_overrides[id] = opts.auto_insert
  order[#order + 1] = id
  M.current = id

  vim.api.nvim_create_autocmd("BufWipeout", {
    buffer = buf,
    once = true,
    callback = function()
      if terminals[id] then
        remove(id)
        vim.schedule(refresh)
      end
    end,
  })
  local ok, job = pcall(vim.api.nvim_buf_call, buf, function()
    return vim.fn.jobstart(cmd or Config.opts.shell, {
      term = true,
      cwd = opts.cwd,
      env = opts.env,
      on_exit = function(_, status)
        vim.schedule(function()
          handle_exit(terminal, opts.auto_close, status)
        end)
      end,
    })
  end)
  if not ok or job <= 0 then
    rollback(terminal, previous)
    return nil, "failed to start terminal: " .. tostring(job)
  end
  terminal.job = job
  if terminal.auto_name then
    start_process_name_timer()
  end
  setup_autoinsert(terminal)
  local keys_ok, keys_err = pcall(require("terminaut.panel").setup_terminal_keys, terminal)
  if not keys_ok then
    rollback(terminal, previous)
    return nil, "failed to configure terminal keys: " .. tostring(keys_err)
  end
  on_change("selected")
  terminal.initializing = false
  if leaving_terminal then
    local win = vim.api.nvim_get_current_win()
    -- Let the previous terminal finish leaving terminal mode first.
    vim.defer_fn(function()
      schedule_insert(terminal, win, M.start_insert_enabled(terminal.id))
    end, 10)
  end
  return id
end

---@param id integer
---@return boolean? ok
---@return string? err
function M.select(id)
  if not terminals[id] then
    return nil, unknown_terminal(id)
  end
  M.current = id
  on_change("selected")
  return true
end

---@param id integer
---@param name string
---@return boolean? ok
---@return string? err
function M.rename(id, name)
  local terminal = terminals[id]
  if not terminal then
    return nil, unknown_terminal(id)
  end
  local valid, err = valid_name(name)
  if not valid then
    return nil, err
  end
  terminal.name = name
  terminal.auto_name = false
  stop_process_name_timer_if_idle()
  refresh()
  return true
end

---@param id integer
---@param position integer
---@return boolean? ok
---@return string? err
function M.move(id, position)
  if not terminals[id] then
    return nil, unknown_terminal(id)
  end
  if type(position) ~= "number" or position % 1 ~= 0 or position < 1 or position > #order then
    return nil, "position out of range"
  end
  local index = assert(index_of(id))
  table.remove(order, index)
  table.insert(order, position, id)
  refresh()
  return true
end

remove = function(id)
  if not terminals[id] then
    return
  end
  local index = assert(index_of(id))
  terminals[id] = nil
  identities[id] = nil
  start_insert_overrides[id] = nil
  auto_insert_overrides[id] = nil
  table.remove(order, index)
  stop_process_name_timer_if_idle()
  if M.current == id then
    M.current = order[math.min(index, #order)]
  end
end

---@param id integer
---@return boolean? ok
---@return string? err
function M.close(id)
  local terminal = terminals[id]
  if not terminal then
    return nil, unknown_terminal(id)
  end
  remove(id)
  if not terminal.exited then
    pcall(vim.fn.jobstop, terminal.job)
  end
  refresh()
  delete_buffer(terminal)
  return true
end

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
  if opts.unsafe then
    profile.unsafe = true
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

-- These are VS Code's built-in quick-launch profiles for Linux and macOS.
local function unix_profiles()
  local profiles, by_name = {}, {}
  local login = require("terminaut.util").is_mac() and { "-l" } or {}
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

  -- Keep the built-in profile ordering from VS Code.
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
  -- PowerShell is one menu profile: prefer PowerShell 7, then Windows PowerShell.
  pwsh_paths[#pwsh_paths + 1] = sysdir .. "\\WindowsPowerShell\\v1.0\\powershell.exe"
  add_first("PowerShell", pwsh_paths, nil, "")

  -- Find Git Bash from Git on PATH and VS Code's common install locations.
  add_first("Git Bash", git_bash_paths(), { "--login", "-i" }, "")

  add_first("Command Prompt", { sysdir .. "\\cmd.exe", windir .. "\\System32\\cmd.exe" }, nil, "")

  -- WSL profiles are detected separately by VS Code and exclude Docker's
  -- internal distributions. Keep discovery bounded to avoid delaying the UI.
  local wsl = sysdir .. "\\wsl.exe"
  if exists(wsl) then
    local ok, result = pcall(function()
      return vim
        .system({ wsl, "-l", "-q" }, {
          env = { WSL_UTF8 = "0" },
          text = false,
        })
        :wait(1000)
    end)
    if ok and result and result.code == 0 and result.stdout then
      local output = vim.iconv(result.stdout, "utf-16le", "utf-8") or ""
      output = output:gsub("^\239\187\191", "")
      for line in output:gmatch("[^\r\n]+") do
        local distro = vim.trim(line)
        if distro ~= "" and not distro:lower():match("^docker%-desktop") then
          local icon = ""
          if distro:lower():find("ubuntu", 1, true) then
            icon = ""
          elseif distro:lower():find("debian", 1, true) then
            icon = ""
          end
          add(profiles, by_name, distro .. " (WSL)", { wsl, "-d", distro }, { icon = icon })
        end
      end
    end
  end

  return profiles
end

---@return terminaut.ShellProfile[]
function M.shell_profiles()
  local config = require("terminaut.config").opts
  local profiles, by_name = {}, {}
  local detected = require("terminaut.util").is_windows() and win_profiles() or unix_profiles()
  for _, profile in ipairs(detected) do
    add(profiles, by_name, profile.name, profile.cmd, profile)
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
