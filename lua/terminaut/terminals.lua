local M = {}
local Terminal = {}
local Config = require("terminaut.config")
local Keys = require("terminaut.keys")
local ProcessTracker = require("terminaut.process_tracker")
local Processes = require("terminaut.processes")
local Profiles = require("terminaut.profiles")
Terminal.__index = function(self, key)
  if key == "exited" then
    return self.exit_status ~= nil
  end
  return Terminal[key]
end

---@type table<integer, terminaut.Terminal>
local terminals = {}
---@type integer[]
local order = {}
local next_id = 0
---@type fun()?
local on_select
---@type fun()?
local on_update
local remove
---@type integer?
M.current = nil

---@class terminaut.Terminal
---@field id integer
---@field name string
---@field default_name? string
---@field auto_name? boolean
---@field icon? string
---@field buf integer
---@field job integer
---@field exit_status? integer
---@field identity terminaut.TerminalIdentity
---@field options terminaut.TerminalOptions
---@field initializing boolean
---@field exited boolean

---@class terminaut.TerminalOptions
---@field start_insert boolean
---@field auto_insert boolean
---@field auto_close boolean

---@class terminaut.TerminalIdentity
---@field command terminaut.Command
---@field cwd string
---@field env? terminaut.Environment
---@field count integer

--- Called after creation or selection; the UI responds by showing the selected terminal.
---@param callback fun()
function M.on_select(callback)
  on_select = callback
end

--- Called after non-selection model changes; the UI responds by refreshing its display.
---@param callback fun()
function M.on_update(callback)
  on_update = callback
end

local function notify_view(callback)
  if callback then
    local ok, err = pcall(callback)
    if not ok then
      pcall(vim.notify, "Terminaut UI update failed: " .. tostring(err), vim.log.levels.ERROR, { title = "Terminaut" })
    end
  end
end

local function update_view()
  notify_view(on_update)
end

local function select_view()
  notify_view(on_select)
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

local function valid_command(command)
  if type(command) == "string" then
    return command:match("%S") ~= nil
  end
  if type(command) ~= "table" or not vim.islist(command) or #command == 0 then
    return false
  end
  if type(command[1]) ~= "string" or not command[1]:match("%S") then
    return false
  end
  for index = 2, #command do
    if type(command[index]) ~= "string" then
      return false
    end
  end
  return true
end

local function validate_create(command, opts)
  if not valid_command(command) then
    return nil, "command must be a nonempty string or list of arguments"
  end
  if opts.name ~= nil and type(opts.name) ~= "string" then
    return nil, "name must be a string"
  end
  if opts.icon ~= nil and type(opts.icon) ~= "string" then
    return nil, "icon must be a string"
  end
  if opts.cwd ~= nil and type(opts.cwd) ~= "string" then
    return nil, "cwd must be a string"
  end
  if opts.env ~= nil then
    if type(opts.env) ~= "table" then
      return nil, "env must be a table"
    end
    for key, value in pairs(opts.env) do
      if type(key) ~= "string" or type(value) ~= "string" then
        return nil, "environment keys and values must be strings"
      end
    end
  end
  if opts.count ~= nil and (type(opts.count) ~= "number" or opts.count < 1 or opts.count % 1 ~= 0) then
    return nil, "count must be a positive integer"
  end
  for _, key in ipairs({ "start_insert", "auto_insert", "auto_close" }) do
    if opts[key] ~= nil and type(opts[key]) ~= "boolean" then
      return nil, key .. " must be a boolean"
    end
  end
  return true
end

---@param terminal terminaut.Terminal
local function delete_buffer(terminal)
  pcall(function()
    if vim.api.nvim_buf_is_valid(terminal.buf) then
      vim.api.nvim_buf_delete(terminal.buf, { force = true })
    end
  end)
end

---@return terminaut.TerminalInfo[]
function M.list()
  local ret = {}
  for _, id in ipairs(order) do
    local terminal = terminals[id]
    ret[#ret + 1] = {
      id = terminal.id,
      name = terminal.name,
      default_name = terminal.default_name,
      auto_name = terminal.auto_name,
      icon = terminal.icon,
      buf = terminal.buf,
      job = terminal.job,
      exited = terminal.exited,
      status = terminal.exit_status,
    }
  end
  return ret
end

---@param id integer
---@return terminaut.Terminal?
function M.get(id)
  return terminals[id]
end

---@param callback fun(has_child_process: boolean?)
function Terminal:has_child_process(callback)
  return Processes.has_child_process(self, callback)
end

---@param cmd terminaut.Command
---@param opts? terminaut.CreateOpts
---@return terminaut.TerminalIdentity
local function identity(cmd, opts)
  opts = opts or {}
  local cwd = vim.fs.normalize(opts.cwd or vim.fn.getcwd(0))
  return {
    command = vim.deepcopy(cmd),
    cwd = vim.fs.normalize(vim.fn.fnamemodify(cwd, ":p")),
    env = vim.deepcopy(opts.env),
    count = opts.count or vim.v.count1,
  }
end

---@param cmd? terminaut.Command
---@param opts? terminaut.CreateOpts
---@return terminaut.Terminal?
function M.find(cmd, opts)
  if opts ~= nil and type(opts) ~= "table" then
    return nil
  end
  opts = opts or {}
  local command = cmd == nil and Config.opts.shell or cmd
  if not validate_create(command, opts) then
    return nil
  end
  local wanted = identity(command, opts)
  for _, id in ipairs(order) do
    if vim.deep_equal(terminals[id].identity, wanted) then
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
        enabled = terminal.options.start_insert
      else
        enabled = terminal.options.auto_insert
      end
      schedule_insert(terminal, vim.api.nvim_get_current_win(), enabled)
    end,
  })
end

local function rollback(terminal)
  if terminal.job > 0 then
    pcall(vim.fn.jobstop, terminal.job)
  end
  delete_buffer(terminal)
end

---@param status integer
function Terminal:finish(status)
  if terminals[self.id] ~= self then
    return
  end
  self.exit_status = status
  if self.auto_name and self.default_name then
    self.name = self.default_name
  end
  ProcessTracker.stop_if_idle()
  if self.options.auto_close then
    self:close()
    return
  end
  update_view()
end

---@param name string?
---@return boolean changed
function Terminal:update_process_name(name)
  if terminals[self.id] ~= self or self.exited or not self.auto_name then
    return false
  end
  name = name or self.default_name
  if not name or name == self.name then
    return false
  end
  self.name = name
  return true
end

---@param cmd? terminaut.Command
---@param opts? terminaut.CreateOpts
---@return integer? id
---@return string? err
function M.create(cmd, opts)
  if opts ~= nil and type(opts) ~= "table" then
    return nil, "terminal options must be a table"
  end
  opts = vim.deepcopy(opts or {})
  local command = cmd == nil and Config.opts.shell or cmd
  local valid, err = validate_create(command, opts)
  if not valid then
    return nil, err
  end
  if cmd == nil and opts.icon == nil then
    opts.icon = Profiles.default_shell_icon(Config.opts.shell)
  end
  local leaving_terminal = vim.api.nvim_get_mode().mode == "t"
  local leaving_win = leaving_terminal and vim.api.nvim_get_current_win() or nil
  local key = identity(command, opts)
  if opts.auto_close == nil then
    opts.auto_close = Config.opts.auto_close
  end
  if opts.start_insert == nil then
    opts.start_insert = Config.opts.start_insert
  end
  if opts.auto_insert == nil then
    opts.auto_insert = Config.opts.auto_insert
  end
  local id = next_id + 1
  local name = opts.name
  if name == nil then
    local shell_command = command
    local executable = Profiles.shell_executable(shell_command)
    name = vim.fn.fnamemodify(executable or "", ":t")
  end
  valid, err = valid_name(name)
  if not valid then
    return nil, err
  end
  local buf_ok, buf = pcall(vim.api.nvim_create_buf, false, true)
  if not buf_ok then
    return nil, "failed to create terminal buffer: " .. tostring(buf)
  end
  local terminal = setmetatable({
    id = id,
    name = name,
    default_name = name,
    auto_name = opts.name == nil,
    icon = opts.icon,
    buf = buf,
    job = 0,
    initializing = true,
    identity = key,
    options = {
      start_insert = opts.start_insert,
      auto_insert = opts.auto_insert,
      auto_close = opts.auto_close,
    },
  }, Terminal)
  local stage = "configure terminal buffer"
  local ok, setup_err = xpcall(function()
    vim.bo[buf].bufhidden = "hide"
    vim.api.nvim_create_autocmd("BufWipeout", {
      buffer = buf,
      once = true,
      callback = function()
        if terminals[id] == terminal then
          remove(id)
          if not terminal.exited and terminal.job > 0 then
            pcall(vim.fn.jobstop, terminal.job)
          end
          vim.schedule(update_view)
        end
      end,
    })
    setup_autoinsert(terminal)
    stage = "configure terminal keys"
    Keys.setup_terminal(terminal)
    stage = "start terminal process"
    vim.api.nvim_buf_call(buf, function()
      terminal.job = vim.fn.jobstart(command, {
        term = true,
        cwd = opts.cwd,
        env = opts.env,
        on_exit = function(_, status)
          vim.schedule(function()
            terminal:finish(status)
          end)
        end,
      })
    end)
    if type(terminal.job) ~= "number" or terminal.job <= 0 then
      error("jobstart returned " .. tostring(terminal.job))
    end
  end, debug.traceback)
  if not ok then
    rollback(terminal)
    return nil, ("failed to %s: %s"):format(stage, tostring(setup_err))
  end

  next_id = id
  terminals[id] = terminal
  order[#order + 1] = id
  M.current = id
  select_view()
  terminal.initializing = false
  if terminal.auto_name then
    local tracking_ok, tracking_err = ProcessTracker.start(function()
      local active = {}
      for _, terminal_id in ipairs(order) do
        active[#active + 1] = terminals[terminal_id]
      end
      return active
    end, update_view)
    if not tracking_ok then
      pcall(
        vim.notify,
        "Terminal created, but process-name tracking could not start: " .. tostring(tracking_err),
        vim.log.levels.WARN,
        { title = "Terminaut" }
      )
    end
  end
  if leaving_terminal then
    -- Let the previous terminal finish leaving terminal mode first.
    pcall(vim.defer_fn, function()
      schedule_insert(terminal, leaving_win, terminal.options.start_insert)
    end, 10)
  end
  return id
end

---@return boolean? ok
---@return string? err
function Terminal:select()
  if terminals[self.id] ~= self then
    return nil, unknown_terminal(self.id)
  end
  M.current = self.id
  select_view()
  return true
end

---@param name string
---@return boolean? ok
---@return string? err
function Terminal:rename(name)
  if terminals[self.id] ~= self then
    return nil, unknown_terminal(self.id)
  end
  local valid, err = valid_name(name)
  if not valid then
    return nil, err
  end
  self.name = name
  self.auto_name = false
  ProcessTracker.stop_if_idle()
  update_view()
  return true
end

---@param position integer
---@return boolean? ok
---@return string? err
function Terminal:move(position)
  if terminals[self.id] ~= self then
    return nil, unknown_terminal(self.id)
  end
  if type(position) ~= "number" or position % 1 ~= 0 or position < 1 or position > #order then
    return nil, "position out of range"
  end
  local index = assert(index_of(self.id))
  table.remove(order, index)
  table.insert(order, position, self.id)
  update_view()
  return true
end

remove = function(id)
  if not terminals[id] then
    return
  end
  local index = assert(index_of(id))
  terminals[id] = nil
  table.remove(order, index)
  ProcessTracker.stop_if_idle()
  if M.current == id then
    M.current = order[math.min(index, #order)]
  end
end

---@return boolean? ok
---@return string? err
function Terminal:close()
  if terminals[self.id] ~= self then
    return nil, unknown_terminal(self.id)
  end
  remove(self.id)
  if not self.exited then
    pcall(vim.fn.jobstop, self.job)
  end
  update_view()
  delete_buffer(self)
  return true
end

function M.select(id)
  local terminal = terminals[id]
  if not terminal then
    return nil, unknown_terminal(id)
  end
  return terminal:select()
end

function M.rename(id, name)
  local terminal = terminals[id]
  if not terminal then
    return nil, unknown_terminal(id)
  end
  return terminal:rename(name)
end

function M.move(id, position)
  local terminal = terminals[id]
  if not terminal then
    return nil, unknown_terminal(id)
  end
  return terminal:move(position)
end

function M.close(id)
  local terminal = terminals[id]
  if not terminal then
    return nil, unknown_terminal(id)
  end
  return terminal:close()
end

return M
