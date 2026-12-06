local M = {}

local Config = require("terminaut.config")
local Panel = require("terminaut.panel")
local Terminal = require("terminaut.core")

Terminal.on_change(function(event)
  if event == "selected" then
    Panel.show()
  else
    Panel.refresh()
  end
end)

---@param opts? terminaut.Config
function M.setup(opts)
  Config.setup(opts)
end

M.create = Terminal.create

M.show = Panel.show

M.hide = Panel.hide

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
  if vim.fn.bufwinid(terminal.buf) ~= -1 then
    return Panel.hide()
  end
  return Terminal.select(terminal.id)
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
    if Panel.is_visible() and vim.api.nvim_get_current_buf() == Terminal.get(Terminal.current).buf then
      return Panel.hide()
    end
    return Terminal.select(Terminal.current)
  end
  local terminal = Terminal.find(cmd, opts)
  if not terminal then
    local id, err = Terminal.create(cmd, opts)
    return id and true or nil, err
  end
  if vim.api.nvim_get_current_buf() == terminal.buf then
    return Panel.hide()
  end
  return Terminal.select(terminal.id)
end

M.select = Terminal.select

M.rename = Terminal.rename

M.close = Terminal.close

M.move = Terminal.move

M.list = Terminal.list

---@return integer?
function M.current()
  return Terminal.current
end

return M
