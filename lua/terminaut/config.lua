local M = {}

---@type terminaut.Config
local defaults = {
  height = 15,
  auto_insert = true,
  auto_close = false,
  shell = { detect = true, profiles = {} },
  sidebar = { position = "right", width = 24 },
  keys = {
    term_normal = { "<Esc>", "term_normal", mode = "t", expr = true, desc = "Double escape to normal mode" },
    q = "hide",
    gf = "open_file",
  },
}

M.opts = vim.deepcopy(defaults)

---@param opts? terminaut.Config
---@return boolean? ok
---@return string? err
function M.setup(opts)
  opts = vim.deepcopy(opts or {})
  local Keys = require("terminaut.keys")
  local keys, err = Keys.merge(defaults.keys, opts.keys)
  if not keys then
    return nil, err
  end
  opts.keys = nil
  local merged = vim.tbl_deep_extend("force", vim.deepcopy(defaults), opts)
  merged.keys = keys
  if type(merged.shell) ~= "table" or vim.islist(merged.shell)
    or type(merged.shell.detect) ~= "boolean" or type(merged.shell.profiles) ~= "table"
    or not vim.islist(merged.shell.profiles)
  then
    return nil, "shell must contain detect and profiles options"
  end
  local function command_valid(cmd)
    if type(cmd) == "string" then return cmd:match("%S") ~= nil end
    if type(cmd) ~= "table" or not vim.islist(cmd) or #cmd == 0 then return false end
    for _, arg in ipairs(cmd) do
      if type(arg) ~= "string" or arg == "" then return false end
    end
    return true
  end
  if merged.shell.default ~= nil and not command_valid(merged.shell.default) then
    return nil, "shell.default must be a nonempty command"
  end
  for _, profile in ipairs(merged.shell.profiles) do
    if type(profile) ~= "table" or type(profile.name) ~= "string"
      or not profile.name:match("%S")
    then
      return nil, "shell profiles require a name"
    end
    if profile.cmd ~= nil and not command_valid(profile.cmd) then
      return nil, "shell profile command must be a nonempty command"
    end
    if profile.path ~= nil and not command_valid(profile.path) then
      return nil, "shell profile path must be a nonempty command"
    end
    if profile.cmd == nil and profile.path == nil then
      return nil, "shell profiles require a command or path"
    end
    if profile.args ~= nil and not command_valid(profile.args) then
      return nil, "shell profile args must be strings"
    end
    if profile.env ~= nil and type(profile.env) ~= "table" then
      return nil, "shell profile env must be a table"
    end
  end
  if merged.height < 1 or merged.height % 1 ~= 0 then
    return nil, "height must be a positive integer"
  end
  if merged.sidebar.width < 1 or merged.sidebar.width % 1 ~= 0 then
    return nil, "sidebar width must be a positive integer"
  end
  if merged.sidebar.position ~= "left" and merged.sidebar.position ~= "right" then
    return nil, "sidebar position must be left or right"
  end
  local mappings
  mappings, err = Keys.resolve(merged.keys)
  if not mappings then
    return nil, err
  end
  M.opts = merged
  return true
end

return M
