local M = {}

local Terminal = require("terminaut.terminal")
local UI = require("terminaut.ui")

Terminal.on_change(function(event)
  if event == "selected" then
    UI.show()
  else
    UI.refresh()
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
  local ok, err = require("terminaut.config").setup(opts)
  if not ok then
    vim.notify(err, vim.log.levels.ERROR, { title = "Terminaut" })
    return nil, err
  end
  require("terminaut.commands").setup()
  return true
end

---@param cmd? string|string[]
---@param opts? terminaut.CreateOpts
---@return integer? id
---@return string? err
function M.create(cmd, opts)
  return Terminal.create(cmd, opts)
end

---@return boolean? ok
---@return string? err
function M.show()
  return require("terminaut.ui").show()
end

---@return boolean ok
function M.hide()
  return require("terminaut.ui").hide()
end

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
    return UI.hide()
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
    return UI.hide()
  end
  return Terminal.select(terminal.id)
end

---@param id integer
---@return boolean? ok
---@return string? err
function M.select(id)
  return require("terminaut.terminal").select(id)
end

---@param id integer
---@param name string
---@return boolean? ok
---@return string? err
function M.rename(id, name)
  return require("terminaut.terminal").rename(id, name)
end

---@param id integer
---@return boolean? ok
---@return string? err
function M.close(id)
  return require("terminaut.terminal").close(id)
end

---@param id integer
---@param position integer 1-based destination
---@return boolean? ok
---@return string? err
function M.move(id, position)
  return require("terminaut.terminal").move(id, position)
end

---@return terminaut.Terminal[]
function M.list()
  return require("terminaut.terminal").list()
end

---@return integer?
function M.current()
  return require("terminaut.terminal").current
end

return M
