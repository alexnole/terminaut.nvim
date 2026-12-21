local version = vim.version()
if vim.version.cmp(version, { 0, 11, 0 }) < 0 then
  local detected = ("%d.%d.%d"):format(version.major, version.minor, version.patch)
  if version.prerelease then
    detected = detected .. "-" .. version.prerelease
  end
  error("terminaut.nvim requires Neovim 0.11.0 or newer (detected " .. detected .. ")", 0)
end

local M = {}

local Config = require("terminaut.config")
local Panel = require("terminaut.panel")
local Terminal = require("terminaut.terminals")

Terminal.on_select(Panel.show)
Terminal.on_update(Panel.refresh)

---@param opts? terminaut.Config
---@return boolean? ok
---@return string? err
function M.setup(opts)
  local ok, err = Config.setup(opts)
  if not ok then
    return nil, err
  end
  require("terminaut.commands").setup()
  return true
end

---@param cmd? terminaut.Command
---@param opts? terminaut.CreateOpts
---@return integer? id
---@return string? err
M.create = Terminal.create

---@return boolean? ok
---@return string? err
M.show = Panel.show

---@return boolean? ok
---@return string? err
M.hide = Panel.hide

---@param layout "horizontal"|"float"
---@return boolean? ok
---@return string? err
M.set_layout = Panel.set_layout

---@return boolean? ok
---@return string? err
function M.cycle_layout()
  return Panel.set_layout(Config.opts.layout == "horizontal" and "float" or "horizontal")
end

---@param position? "left"|"right"
---@return boolean? ok
---@return string? err
function M.set_sidebar_position(position)
  if position == nil then
    position = Config.opts.sidebar.position == "left" and "right" or "left"
  end
  return Panel.set_sidebar_position(position)
end

function M.cycle_sidebar_position()
  return M.set_sidebar_position()
end

---@param cmd? terminaut.Command
---@param opts? terminaut.CreateOpts
---@return boolean? ok
---@return string? err
function M.toggle(cmd, opts)
  if cmd == nil and opts == nil then
    if Panel.is_visible() then
      return Panel.hide()
    end
    if Terminal.current then
      return Panel.show()
    end
    local id, err = Terminal.create()
    return id and true or nil, err
  end
  local terminal = Terminal.find(cmd, opts)
  if not terminal then
    local id, err = Terminal.create(cmd, opts)
    return id and true or nil, err
  end
  if Panel.is_visible() and Terminal.current == terminal.id then
    return Panel.hide()
  end
  return terminal:select()
end

---@param cmd? terminaut.Command
---@param opts? terminaut.CreateOpts
---@return boolean? ok
---@return string? err
function M.focus(cmd, opts)
  if cmd == nil and opts == nil then
    if not Terminal.current then
      local id, err = Terminal.create()
      return id and true or nil, err
    end
    if Panel.is_focused() then
      return Panel.hide()
    end
    return Terminal.get(Terminal.current):select()
  end
  local terminal = Terminal.find(cmd, opts)
  if not terminal then
    local id, err = Terminal.create(cmd, opts)
    return id and true or nil, err
  end
  if Panel.is_focused() and Terminal.current == terminal.id then
    return Panel.hide()
  end
  return terminal:select()
end

---@param id integer
---@return boolean? ok
---@return string? err
M.select = Terminal.select

---@param id integer
---@param name string
---@return boolean? ok
---@return string? err
M.rename = Terminal.rename

---@param id integer
---@return boolean? ok
---@return string? err
M.close = Terminal.close

---@param id integer
---@param position integer
---@return boolean? ok
---@return string? err
M.move = Terminal.move

---@return terminaut.TerminalInfo[]
M.list = Terminal.list

---@return integer?
function M.current()
  return Terminal.current
end

return M
