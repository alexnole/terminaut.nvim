local M = {}

local function system()
  return vim.uv.os_uname().sysname
end

function M.is_windows()
  return system() == "Windows_NT"
end

function M.is_mac()
  return system() == "Darwin"
end

function M.is_linux()
  return system() == "Linux"
end

local function read_proc_file(path, size)
  local fd = vim.uv.fs_open(path, "r", 0)
  if not fd then
    return nil
  end
  local data = vim.uv.fs_read(fd, size or 4096, 0)
  vim.uv.fs_close(fd)
  return data
end

--- Return the foreground process name for a Linux terminal job.
---@param terminal terminaut.Terminal?
---@return string?
function M.foreground_process_name(terminal)
  if not M.is_linux() or not terminal or terminal.exited or terminal.job <= 0 then
    return nil
  end
  local ok, pid = pcall(vim.fn.jobpid, terminal.job)
  if not ok or not pid or pid <= 0 then
    return nil
  end
  local stat = read_proc_file(("/proc/%d/stat"):format(pid))
  local fields = stat and stat:match("^%d+ %(.+%) (.*)$")
  if not fields then
    return nil
  end
  local index = 0
  local foreground_pgid
  for field in fields:gmatch("%S+") do
    index = index + 1
    -- stat starts at field 3 (state); tpgid is field 8.
    if index == 6 then
      foreground_pgid = tonumber(field)
      break
    end
  end
  if not foreground_pgid or foreground_pgid <= 0 then
    return nil
  end

  local process_path = ("/proc/%d/cmdline"):format(foreground_pgid)
  local cmdline = read_proc_file(process_path)
  local process = cmdline
  if process then
    local nul = process:find("\0", 1, true)
    process = process:sub(1, nul and nul - 1 or #process)
  end
  if not process or process == "" then
    process = read_proc_file(("/proc/%d/comm"):format(foreground_pgid))
  end
  if not process then
    return nil
  end
  process = vim.fn.fnamemodify(vim.trim(process), ":t"):gsub("^%-", "")
  return process ~= "" and process or nil
end

--- Parse macOS ps output into foreground process names keyed by shell PID.
---@param output string
---@param pids integer[]
---@return table<integer, string>
function M.parse_macos_processes(output, pids)
  local processes, foreground_groups, result = {}, {}, {}
  for line in output:gmatch("[^\n]+") do
    local pid, tpgid, name = line:match("^%s*(%d+)%s+(%-?%d+)%s+(%S+)%s*$")
    pid, tpgid = tonumber(pid), tonumber(tpgid)
    if pid then
      processes[pid] = name
      foreground_groups[pid] = tpgid
    end
  end
  for _, pid in ipairs(pids) do
    local tpgid = foreground_groups[pid]
    local name = tpgid and processes[tpgid]
    if name then
      result[pid] = name:gsub("^%-", "")
    end
  end
  return result
end

--- Query foreground process names for the given macOS terminal jobs.
---@param terminals terminaut.Terminal[]
---@param callback fun(names: table<integer, string>)
function M.macos_foreground_process_names(terminals, callback)
  local pids = {}
  for _, terminal in ipairs(terminals) do
    local ok, pid = pcall(vim.fn.jobpid, terminal.job)
    if ok and pid and pid > 0 then
      pids[#pids + 1] = pid
    end
  end
  if #pids == 0 then
    callback({})
    return
  end

  vim.system(
    { "ps", "-axo", "pid=,tpgid=,ucomm=" },
    { text = true, timeout = 1000 },
    vim.schedule_wrap(function(result)
      if result.code ~= 0 then
        callback({})
        return
      end
      callback(M.parse_macos_processes(result.stdout or "", pids))
    end)
  )
end

local windows_shells = {
  ["bash.exe"] = true,
  ["cmd.exe"] = true,
  ["git-bash.exe"] = true,
  ["git-cmd.exe"] = true,
  ["ubuntu.exe"] = true,
  ["ubuntu1804.exe"] = true,
  ["debian.exe"] = true,
  ["kali.exe"] = true,
  ["opensuse-42.exe"] = true,
  ["sles-12.exe"] = true,
  ["powershell.exe"] = true,
  ["pwsh.exe"] = true,
  ["wsl.exe"] = true,
}

local windows_helpers = {
  ["conhost.exe"] = true,
}

--- Parse a PowerShell process snapshot into heuristic terminal process names.
---@param output string
---@param pids integer[]
---@return table<integer, string>
function M.parse_windows_processes(output, pids)
  local processes, children, result = {}, {}, {}
  for line in output:gmatch("[^\r\n]+") do
    local pid, ppid, name = line:match("^(%d+)|(%d+)|([^|]+)$")
    pid, ppid = tonumber(pid), tonumber(ppid)
    if pid and ppid and name then
      name = name:lower()
      processes[pid] = name
      children[ppid] = children[ppid] or {}
      children[ppid][#children[ppid] + 1] = pid
    end
  end

  for _, root_pid in ipairs(pids) do
    local pid = root_pid
    local seen = {}
    while processes[pid] and windows_shells[processes[pid]] and not seen[pid] do
      seen[pid] = true
      local child
      for _, child_pid in ipairs(children[pid] or {}) do
        local child_name = processes[child_pid]
        if child_name and not windows_helpers[child_name] then
          child = child_pid
          break
        end
      end
      if not child then
        break
      end
      pid = child
    end
    local name = processes[pid]
    if name then
      result[root_pid] = name
    end
  end
  return result
end

--- Query Windows process names for terminal jobs asynchronously.
---@param terminals terminaut.Terminal[]
---@param callback fun(names: table<integer, string>)
function M.windows_foreground_process_names(terminals, callback)
  local pids = {}
  for _, terminal in ipairs(terminals) do
    local ok, pid = pcall(vim.fn.jobpid, terminal.job)
    if ok and pid and pid > 0 then
      pids[#pids + 1] = pid
    end
  end
  if #pids == 0 then
    callback({})
    return
  end

  local script = [[
    Get-CimInstance -ClassName Win32_Process -Property ProcessId,ParentProcessId,Name |
      ForEach-Object { '{0}|{1}|{2}' -f $_.ProcessId,$_.ParentProcessId,$_.Name }
  ]]
  local ok = pcall(
    vim.system,
    { "powershell.exe", "-NoLogo", "-NoProfile", "-NonInteractive", "-Command", script },
    { text = true, timeout = 1500 },
    vim.schedule_wrap(function(result)
      if result.code ~= 0 then
        callback({})
        return
      end
      callback(M.parse_windows_processes(result.stdout or "", pids))
    end)
  )
  if not ok then
    callback({})
  end
end

--- Check whether a live terminal has a child process.
---@param terminal terminaut.Terminal?
---@param callback fun(has_child_process: boolean?)
function M.has_child_process(terminal, callback)
  if not terminal or terminal.exited or terminal.job <= 0 then
    callback(false)
    return
  end
  local ok, pid = pcall(vim.fn.jobpid, terminal.job)
  if not ok then
    callback(nil)
    return
  end
  if pid <= 0 then
    callback(nil)
    return
  end
  if M.is_linux() then
    local path = ("/proc/%d/task/%d/children"):format(pid, pid)
    local read_ok, lines = pcall(vim.fn.readfile, path)
    if read_ok then
      callback(lines[1] ~= nil and lines[1]:match("%S") ~= nil)
    else
      callback(nil)
    end
    return
  end
  if M.is_mac() then
    local started = pcall(
      vim.system,
      { "pgrep", "-P", tostring(pid) },
      { text = true, timeout = 1000 },
      vim.schedule_wrap(function(result)
        if result.code == 0 then
          callback(result.stdout ~= "")
        elseif result.code == 1 then
          callback(false)
        else
          callback(nil)
        end
      end)
    )
    if not started then
      callback(nil)
    end
    return
  elseif M.is_windows() then
    local command = (
      "Get-CimInstance Win32_Process | Where-Object { $_.ParentProcessId -eq %d } "
      .. "| Select-Object -First 1 -ExpandProperty ProcessId"
    ):format(pid)
    local started = pcall(
      vim.system,
      { "powershell.exe", "-NoProfile", "-NonInteractive", "-Command", command },
      { text = true, timeout = 1500 },
      vim.schedule_wrap(function(result)
        if result.code == 0 then
          callback(vim.trim(result.stdout or "") ~= "")
        else
          callback(nil)
        end
      end)
    )
    if not started then
      callback(nil)
    end
    return
  end
  callback(nil)
end

return M
