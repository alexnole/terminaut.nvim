local M = {}

local key_options =
  { mode = true, desc = true, expr = true, silent = true, nowait = true, remap = true, replace_keycodes = true }
local actions = {
  term_normal = true,
  hide = true,
  open_file = true,
  nav_h = true,
  nav_j = true,
  nav_k = true,
  nav_l = true,
}

---@type terminaut.ConfigResolved
local defaults = {
  -- Height of the terminal panel.
  height = 15,
  -- Layout used to display terminal sessions.
  layout = "horizontal",
  -- Size and border of the floating terminal layout. Dimensions below 1 are proportions.
  float = { width = 0.8, height = 0.8, border = "rounded" },
  -- Enter terminal mode when creating a terminal.
  start_insert = true,
  -- Enter terminal mode when focusing a running terminal.
  auto_insert = true,
  -- Remove terminals when their process exits.
  auto_close = true,
  -- Command used for new terminals; defaults to the user's shell.
  shell = vim.o.shell,
  ---@type terminaut.ShellProfile[]
  profiles = {},
  ---@type terminaut.SidebarConfig
  sidebar = { position = "right", width = 24 },
  ---@type table<string, terminaut.Key|false>
  keys = {
    term_normal = { "<Esc>", "term_normal", mode = "t", expr = true, desc = "Double escape to normal mode" },
    hide = { "q", "hide", mode = "n", desc = "Hide the terminal panel" },
    open_file = { "gf", "open_file", mode = "n", desc = "Open the file under the cursor" },
  },
}

---@type terminaut.ConfigResolved
M.opts = vim.deepcopy(defaults)

---@param name string
---@param spec terminaut.Key
---@param seen table<string, string>
---@return boolean? valid
---@return string? err
local function validate_key(name, spec, seen)
  if type(name) ~= "string" then
    return nil, "invalid key mapping: " .. tostring(name)
  end
  if type(spec) ~= "table" then
    return nil, "invalid key mapping: " .. name
  end
  if type(spec[1]) ~= "string" or spec[1] == "" then
    return nil, "key must be a nonempty string: " .. name
  end
  if type(spec[2]) ~= "function" and type(spec[2]) ~= "string" then
    return nil, "key action must be a function or string: " .. name
  end
  if type(spec[2]) == "string" and not actions[spec[2]] then
    return nil, "unknown key action: " .. spec[2]
  end
  for field, value in pairs(spec) do
    if field ~= 1 and field ~= 2 then
      if not key_options[field] then
        return nil, ("invalid key option %s: %s"):format(tostring(field), name)
      end
      if field == "desc" and type(value) ~= "string" then
        return nil, "key description must be a string: " .. name
      elseif field ~= "desc" and field ~= "mode" and type(value) ~= "boolean" then
        return nil, "key option must be boolean: " .. tostring(field)
      end
    end
  end
  ---@type terminaut.KeyMode[]
  local modes = {}
  local configured_modes = spec.mode
  if type(configured_modes) == "table" then
    if not vim.islist(configured_modes) then
      return nil, "key mode must be a mode or list of modes: " .. name
    end
    ---@cast configured_modes terminaut.KeyMode[]
    vim.list_extend(modes, configured_modes)
  elseif configured_modes ~= nil then
    if configured_modes ~= "n" and configured_modes ~= "t" then
      return nil, "key mode must be n or t: " .. name
    end
    modes[1] = configured_modes
  else
    modes[1] = "n"
  end
  if #modes == 0 then
    return nil, "key mode must not be empty: " .. name
  end
  local lhs = vim.api.nvim_replace_termcodes(spec[1], true, true, true)
  for _, mode in ipairs(modes) do
    if mode ~= "n" and mode ~= "t" then
      return nil, "key mode must be n or t: " .. name
    end
    local key = mode .. ":" .. lhs
    if seen[key] then
      return nil, ("duplicate key mapping %s in mode %s (%s and %s)"):format(spec[1], mode, seen[key], name)
    end
    seen[key] = name
  end
  return true
end

---@param keys table<string, terminaut.Key|false>
---@return terminaut.Key[]? mappings
---@return string? err
function M.resolve_keys(keys)
  if type(keys) ~= "table" or vim.islist(keys) then
    return nil, "keys must be a table of named mappings"
  end
  local mappings, seen = {}, {}
  local names = vim.tbl_keys(keys)
  table.sort(names, function(a, b)
    return tostring(a) < tostring(b)
  end)
  for _, name in ipairs(names) do
    local spec = keys[name]
    if spec then
      local ok
      local err
      ok, err = validate_key(name, spec, seen)
      if not ok then
        return nil, err
      end
      mappings[#mappings + 1] = spec
    end
  end
  return mappings
end

---@param opts? terminaut.Config
function M.setup(opts)
  if opts ~= nil and type(opts) ~= "table" then
    return nil, "configuration must be a table"
  end
  local merged = vim.tbl_deep_extend("force", {}, vim.deepcopy(defaults), opts or {})
  local function invalid(message)
    return nil, message
  end
  local function command_valid(cmd)
    if type(cmd) == "string" then
      return cmd:match("%S") ~= nil
    end
    if type(cmd) ~= "table" or not vim.islist(cmd) or #cmd == 0 then
      return false
    end
    if type(cmd[1]) ~= "string" or not cmd[1]:match("%S") then
      return false
    end
    for index = 2, #cmd do
      if type(cmd[index]) ~= "string" then
        return false
      end
    end
    return true
  end
  if not command_valid(merged.shell) then
    return invalid("shell must be a nonempty command string or list of arguments (e.g. { 'zsh' })")
  end
  if type(merged.profiles) ~= "table" or not vim.islist(merged.profiles) then
    return invalid("profiles must be a list")
  end
  for _, profile in ipairs(merged.profiles) do
    if
      type(profile) ~= "table"
      or type(profile.name) ~= "string"
      or not profile.name:match("%S")
      or profile.name:find("[\r\n]")
    then
      return invalid("shell profiles require a name")
    end
    if profile.cmd ~= nil and not command_valid(profile.cmd) then
      return invalid("shell profile command must be a nonempty command")
    end
    if profile.path ~= nil and not command_valid(profile.path) then
      return invalid("shell profile path must be a nonempty command")
    end
    if profile.cmd == nil and profile.path == nil then
      return invalid("shell profiles require a command or path")
    end
    if profile.args ~= nil then
      if type(profile.args) ~= "table" or not vim.islist(profile.args) then
        return invalid("shell profile args must be a list of strings")
      end
      for _, arg in ipairs(profile.args) do
        if type(arg) ~= "string" then
          return invalid("shell profile args must be strings")
        end
      end
    end
    if profile.env ~= nil then
      if type(profile.env) ~= "table" then
        return invalid("shell profile env must be a table")
      end
      for key, value in pairs(profile.env) do
        if type(key) ~= "string" or type(value) ~= "string" then
          return invalid("shell profile environment keys and values must be strings")
        end
      end
    end
    if profile.icon ~= nil and type(profile.icon) ~= "string" then
      return invalid("shell profile icon must be a string")
    end
  end
  if type(merged.height) ~= "number" or merged.height < 1 or merged.height % 1 ~= 0 then
    return invalid("height must be a positive integer")
  end
  if merged.layout ~= "horizontal" and merged.layout ~= "float" then
    return invalid("layout must be horizontal or float")
  end
  if type(merged.float) ~= "table" then
    return invalid("float must be a table")
  end
  for _, dimension in ipairs({ "width", "height" }) do
    local value = merged.float[dimension]
    if type(value) ~= "number" or value <= 0 or (value >= 1 and value % 1 ~= 0) then
      return invalid("float " .. dimension .. " must be a positive integer or proportion less than 1")
    end
  end
  if
    type(merged.float.border) ~= "string"
    or not vim.tbl_contains({ "none", "single", "double", "rounded", "solid", "shadow" }, merged.float.border)
  then
    return invalid("float border must be none, single, double, rounded, solid, or shadow")
  end
  if
    type(merged.sidebar) ~= "table"
    or type(merged.sidebar.width) ~= "number"
    or merged.sidebar.width < 1
    or merged.sidebar.width % 1 ~= 0
  then
    return invalid("sidebar width must be a positive integer")
  end
  if merged.sidebar.position ~= "left" and merged.sidebar.position ~= "right" then
    return invalid("sidebar position must be left or right")
  end
  for _, name in ipairs({ "start_insert", "auto_insert", "auto_close" }) do
    if type(merged[name]) ~= "boolean" then
      return invalid(name .. " must be a boolean")
    end
  end
  local mappings
  local err
  mappings, err = M.resolve_keys(merged.keys)
  if not mappings then
    return invalid(err)
  end
  M.opts = merged
  return true
end

return M
