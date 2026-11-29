local M = {}

local Terminal = require("terminaut.core")
local Panel = require("terminaut.panel")
local Config = require("terminaut.config")

Terminal.on_change(function(event)
  if event == "selected" then
    Panel.show()
  else
    Panel.refresh()
  end
end)

---@class terminaut.Config
---@field height? integer Panel height (default: 15)
---@field auto_insert? boolean Enter terminal mode when focusing a running terminal (default: true)
---@field auto_close? boolean Remove terminals when their process exits (default: false)
---@field sidebar? { position?: "left"|"right", width?: integer } Sidebar position and width
---@field shell? { default?: string|string[], detect?: boolean, profiles?: { name: string, cmd?: string|string[], path?: string|string[], args?: string|string[], env?: table<string,string>, unsafe?: boolean }[] } Shell configuration
---@field keys? table<string, terminaut.Key|string|fun(ctx:terminaut.KeyContext)|false>

---@class terminaut.Key
---@field [1] string Key sequence
---@field [2]? string|fun(ctx:terminaut.KeyContext) Action or mapping string
---@field mode? "n"|"t"|("n"|"t")[]
---@field expr? boolean
---@field desc? string
---@field silent? boolean
---@field nowait? boolean
---@field remap? boolean
---@field replace_keycodes? boolean

---@class terminaut.KeyContext
---@field id integer
---@field buf integer

---@class terminaut.CreateOpts
---@field name? string Display name
---@field cwd? string Working directory
---@field env? table<string, string> Environment overrides
---@field count? integer Distinguishes terminals with the same command and options
---@field auto_insert? boolean Overrides the global auto_insert option
---@field auto_close? boolean Overrides the global auto_close option

---@param opts? terminaut.Config
---@return boolean? ok
---@return string? err
function M.setup(opts)
  local ok, err = Config.setup(opts)
  if not ok then
    vim.notify(err, vim.log.levels.ERROR, { title = "Terminaut" })
    return nil, err
  end
  return true
end

---@param cmd? string|string[]
---@param opts? terminaut.CreateOpts
---@return integer? id
---@return string? err
M.create = Terminal.create

---@return boolean? ok
---@return string? err
M.show = Panel.show

---@return boolean ok
M.hide = Panel.hide

---@param cmd? string|string[]
---@param opts? terminaut.CreateOpts
---@return boolean? ok
---@return string? err
function M.toggle(cmd, opts)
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

---@param cmd? string|string[]
---@param opts? terminaut.CreateOpts
---@return boolean? ok
---@return string? err
function M.focus(cmd, opts)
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
---@param position integer 1-based destination
---@return boolean? ok
---@return string? err
M.move = Terminal.move

---@return terminaut.Terminal[]
M.list = Terminal.list

---@return integer?
function M.current()
  return Terminal.current
end

return M
