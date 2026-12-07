local Processes = require("terminaut.processes")

local M = {}
local timer
local scheduled = false
local querying = false
local generation = 0
local exit_group
local active_terminals
local on_names_changed

local function stop()
  generation = generation + 1
  querying = false
  if timer then
    timer:stop()
    timer:close()
    timer = nil
  end
end

local function stop_if_idle()
  if not timer then
    return
  end
  for _, terminal in ipairs(active_terminals()) do
    if terminal.auto_name and not terminal.exited then
      return
    end
  end
  stop()
end

local function update()
  if Processes.is_mac() or Processes.is_windows() then
    if querying then
      return
    end
    local active, by_pid = {}, {}
    for _, terminal in ipairs(active_terminals()) do
      if terminal.auto_name and not terminal.exited then
        local ok, pid = pcall(vim.fn.jobpid, terminal.job)
        if ok and pid and pid > 0 then
          active[#active + 1] = terminal
          by_pid[pid] = terminal
        end
      end
    end
    if #active == 0 then
      stop_if_idle()
      return
    end
    querying = true
    local query = Processes.is_mac() and Processes.macos_foreground_process_names
      or Processes.windows_foreground_process_names
    local request_generation = generation
    local ok = pcall(query, active, function(names)
      vim.schedule(function()
        if request_generation ~= generation then
          return
        end
        querying = false
        local did_change = false
        for pid, terminal in pairs(by_pid) do
          did_change = terminal:update_process_name(names[pid]) or did_change
        end
        if did_change then
          on_names_changed()
        end
        stop_if_idle()
      end)
    end)
    if not ok then
      querying = false
      stop_if_idle()
    end
    return
  end

  local did_change = false
  for _, terminal in ipairs(active_terminals()) do
    if terminal.auto_name and not terminal.exited then
      did_change = terminal:update_process_name(Processes.foreground_process_name(terminal)) or did_change
    end
  end
  if did_change then
    on_names_changed()
  end
  stop_if_idle()
end

---@param get_active fun(): terminaut.Terminal[]
---@param on_names_changed_callback fun()
---@return boolean? ok
---@return string? err
function M.start(get_active, on_names_changed_callback)
  active_terminals, on_names_changed = get_active, on_names_changed_callback
  if not Processes.is_linux() and not Processes.is_mac() and not Processes.is_windows() then
    return true
  end

  local created_timer, created_group = false, false
  local ok, err = xpcall(function()
    if not timer then
      timer = assert(vim.uv.new_timer(), "failed to create process tracker timer")
      created_timer = true
      generation = generation + 1
    end
    if not exit_group then
      exit_group = vim.api.nvim_create_augroup("terminaut_process_tracker", { clear = true })
      created_group = true
      vim.api.nvim_create_autocmd("VimLeavePre", {
        group = exit_group,
        once = true,
        callback = stop,
      })
    end
    if timer:is_active() then
      return
    end
    timer:start(0, Processes.is_windows() and 1000 or 200, function()
      if scheduled then
        return
      end
      scheduled = true
      local scheduled_generation = generation
      vim.schedule(function()
        scheduled = false
        if scheduled_generation == generation then
          update()
        end
      end)
    end)
  end, debug.traceback)
  if not ok then
    if created_timer and timer then
      timer:stop()
      timer:close()
      timer = nil
    end
    if created_group and exit_group then
      pcall(vim.api.nvim_del_augroup_by_id, exit_group)
      exit_group = nil
    end
    return nil, tostring(err)
  end
  return true
end

function M.stop_if_idle()
  if active_terminals then
    stop_if_idle()
  end
end

M.stop = stop

return M
