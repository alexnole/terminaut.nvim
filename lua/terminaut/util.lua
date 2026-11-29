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

--- Return whether a live terminal has a child process.
---@param terminal terminaut.Terminal?
---@return boolean
function M.has_child_process(terminal)
  if not terminal or terminal.exited or terminal.job <= 0 then
    return false
  end
  local pid = vim.fn.jobpid(terminal.job)
  if pid <= 0 then
    return false
  end
  if M.is_linux() then
    local path = ("/proc/%d/task/%d/children"):format(pid, pid)
    local ok, lines = pcall(vim.fn.readfile, path)
    return ok and lines[1] ~= nil and lines[1]:match("%S") ~= nil
  end
  if M.is_mac() then
    local ok, lines = pcall(vim.fn.systemlist, { "ps", "-o", "ppid=", "-ax" })
    if ok and vim.v.shell_error == 0 then
      for _, line in ipairs(lines) do
        if tonumber(line) == pid then
          return true
        end
      end
    end
  elseif M.is_windows() then
    local command = (
      "Get-CimInstance Win32_Process | Where-Object { $_.ParentProcessId -eq %d } "
      .. "| Select-Object -First 1 -ExpandProperty ProcessId"
    ):format(pid)
    local ok, lines = pcall(vim.fn.systemlist, { "powershell", "-NoProfile", "-Command", command })
    return ok and vim.v.shell_error == 0 and lines[1] ~= nil and lines[1]:match("%S") ~= nil
  end
  return false
end

return M
