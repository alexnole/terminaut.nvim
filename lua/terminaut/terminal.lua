local M = {}

---@class terminaut.Terminal
---@field id integer
---@field name string
---@field buf integer
---@field job integer
---@field exited boolean
---@field status? integer

---@type table<integer, terminaut.Terminal>
local terminals = {}
local order = {}
local identities = {}
local auto_insert_overrides = {}
local next_id = 0
local on_change = function() end
M.current = nil

---@param callback fun(event: "changed"|"selected")
function M.on_change(callback)
  on_change = callback
end

local function refresh()
  on_change("changed")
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

function M.get(id)
  return terminals[id]
end

--- Return whether the terminal process has a child process running.
---@param id integer
---@return boolean
function M.has_child_process(id)
  local terminal = terminals[id]
  if not terminal or terminal.exited or terminal.job <= 0 then
    return false
  end
  local pid = vim.fn.jobpid(terminal.job)
  if pid <= 0 then
    return false
  end
  if vim.uv.os_uname().sysname == "Linux" then
    local path = ("/proc/%d/task/%d/children"):format(pid, pid)
    local ok, lines = pcall(vim.fn.readfile, path)
    return ok and lines[1] ~= nil and lines[1]:match("%S") ~= nil
  end
  local system = vim.uv.os_uname().sysname
  if system == "Darwin" then
    local ok, lines = pcall(vim.fn.systemlist, { "ps", "-o", "ppid=", "-ax" })
    if ok and vim.v.shell_error == 0 then
      for _, line in ipairs(lines) do
        if tonumber(line) == pid then
          return true
        end
      end
    end
  elseif system == "Windows_NT" then
    local command = ("Get-CimInstance Win32_Process | Where-Object { $_.ParentProcessId -eq %d } | Select-Object -First 1 -ExpandProperty ProcessId"):format(pid)
    local ok, lines = pcall(vim.fn.systemlist, { "powershell", "-NoProfile", "-Command", command })
    return ok and vim.v.shell_error == 0 and lines[1] ~= nil and lines[1]:match("%S") ~= nil
  end
  return false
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

---@param cmd? string|string[]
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

---@param cmd? string|string[]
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
local function schedule_autoinsert(terminal, win)
  vim.schedule(function()
    if M.auto_insert_enabled(terminal.id)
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
      schedule_autoinsert(terminal, vim.api.nvim_get_current_win())
    end,
  })
end

---@param terminal terminaut.Terminal
---@param previous? integer
local function rollback(terminal, previous)
  M.remove(terminal.id)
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
  if auto_close then
    M.close(terminal.id)
    return
  end
  refresh()
end

---@param cmd? string|string[]
---@param opts? terminaut.CreateOpts
---@return integer? id
---@return string? err
function M.create(cmd, opts)
  local Config = require("terminaut.config")
  opts = vim.deepcopy(opts or {})
  local leaving_terminal = vim.api.nvim_get_mode().mode == "t"
  local key = identity(cmd, opts)
  if opts.auto_close == nil then
    opts.auto_close = Config.opts.auto_close
  end
  local id = next_id + 1
  local name = opts.name
  if name == nil then
    local shell = cmd or Config.opts.shell.default or vim.o.shell
    shell = type(shell) == "table" and shell[1] or shell:match("^%s*(%S+)")
    name = vim.fn.fnamemodify(shell, ":t")
  end
  local valid, err = valid_name(name)
  if not valid then
    return nil, err
  end
  next_id = id
  local previous = M.current
  local buf = vim.api.nvim_create_buf(false, true)
  vim.bo[buf].bufhidden = "hide"
  local terminal = { id = id, name = name, buf = buf, job = 0, exited = false }
  terminals[id] = terminal
  identities[id] = key
  auto_insert_overrides[id] = opts.auto_insert
  order[#order + 1] = id
  M.current = id

  vim.api.nvim_create_autocmd("BufWipeout", {
    buffer = buf,
    once = true,
    callback = function()
      if terminals[id] then
        M.remove(id)
        vim.schedule(refresh)
      end
    end,
  })
  local ok, job = pcall(vim.api.nvim_buf_call, buf, function()
    local env_opts = opts.env
    if type(cmd) == "table" and cmd.env then env_opts = cmd.env end
    return vim.fn.jobstart(cmd or Config.opts.shell.default or vim.o.shell, {
      term = true,
      cwd = opts.cwd,
      env = env_opts,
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
  setup_autoinsert(terminal)
  local keys_ok, keys_err = pcall(require("terminaut.keys").setup_terminal, terminal)
  if not keys_ok then
    rollback(terminal, previous)
    return nil, "failed to configure terminal keys: " .. tostring(keys_err)
  end
  on_change("selected")
  if leaving_terminal then
    local win = vim.api.nvim_get_current_win()
    -- Let the previous terminal finish leaving terminal mode first.
    vim.defer_fn(function()
      schedule_autoinsert(terminal, win)
    end, 10)
  end
  return id
end

function M.select(id)
  if not terminals[id] then
    return nil, unknown_terminal(id)
  end
  M.current = id
  on_change("selected")
  return true
end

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
  refresh()
  return true
end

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

function M.remove(id)
  if not terminals[id] then
    return
  end
  local index = assert(index_of(id))
  terminals[id] = nil
  identities[id] = nil
  auto_insert_overrides[id] = nil
  table.remove(order, index)
  if M.current == id then
    M.current = order[math.min(index, #order)]
  end
end

function M.close(id)
  local terminal = terminals[id]
  if not terminal then
    return nil, unknown_terminal(id)
  end
  M.remove(id)
  if not terminal.exited then
    pcall(vim.fn.jobstop, terminal.job)
  end
  refresh()
  delete_buffer(terminal)
  return true
end

return M
