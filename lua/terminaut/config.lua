local M = {}

local key_options = {
  mode = true, desc = true, expr = true, silent = true, nowait = true, remap = true, replace_keycodes = true,
}
local Actions = { term_normal = true, hide = true, open_file = true }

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

function M.merge_keys(base, keys)
  keys = vim.deepcopy(keys or {})
  for old, new in pairs({ hide = "q", open_file = "gf" }) do
    if keys[old] ~= nil then
      if keys[new] ~= nil then return nil, ("cannot configure both %s and %s"):format(old, new) end
      local spec = keys[old]
      if type(spec) == "table" and spec[2] == nil then spec[2] = old end
      keys[new], keys[old] = spec, nil
    end
  end
  local merged = vim.deepcopy(base)
  for name, spec in pairs(keys) do
    local default = merged[name]
    if type(spec) == "table" and type(default) == "table" then
      merged[name] = vim.tbl_extend("force", default, spec)
    else
      merged[name] = spec
    end
  end
  return merged
end

local function normalize_key(name, spec)
  if type(name) ~= "string" then return nil, "invalid key mapping: " .. tostring(name) end
  if type(spec) == "string" or type(spec) == "function" then return { name, spec } end
  if type(spec) ~= "table" then return nil, "invalid key mapping: " .. name end
  spec = vim.deepcopy(spec)
  if spec[2] == nil then
    if Actions[name] then
      spec[2] = name
    elseif Actions[spec[1]] then
      spec[1], spec[2] = name, spec[1]
    else
      return nil, "custom key requires an action: " .. name
    end
  end
  return spec
end

local function validate_key(name, spec, seen)
  if type(spec[1]) ~= "string" or spec[1] == "" then return nil, "key must be a nonempty string: " .. name end
  if type(spec[2]) ~= "function" and type(spec[2]) ~= "string" then
    return nil, "key action must be a function or string: " .. name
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
  local modes = type(spec.mode) == "table" and spec.mode or { spec.mode or "n" }
  if #modes == 0 then return nil, "key mode must not be empty: " .. name end
  local lhs = vim.api.nvim_replace_termcodes(spec[1], true, true, true)
  for _, mode in ipairs(modes) do
    if mode ~= "n" and mode ~= "t" then return nil, "key mode must be n or t: " .. name end
    local key = mode .. ":" .. lhs
    if seen[key] then
      return nil, ("duplicate key mapping %s in mode %s (%s and %s)"):format(spec[1], mode, seen[key], name)
    end
    seen[key] = name
  end
  return true
end

function M.resolve_keys(keys)
  local mappings, seen = {}, {}
  local names = vim.tbl_keys(keys)
  table.sort(names, function(a, b) return tostring(a) < tostring(b) end)
  for _, name in ipairs(names) do
    if keys[name] ~= false then
      local spec, err = normalize_key(name, keys[name])
      if not spec then return nil, err end
      local ok
      ok, err = validate_key(name, spec, seen)
      if not ok then return nil, err end
      mappings[#mappings + 1] = spec
    end
  end
  return mappings
end

---@param opts? terminaut.Config
---@return boolean? ok
---@return string? err
function M.setup(opts)
  opts = vim.deepcopy(opts or {})
  local keys, err = M.merge_keys(defaults.keys, opts.keys)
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
  mappings, err = M.resolve_keys(merged.keys)
  if not mappings then
    return nil, err
  end
  M.opts = merged
  require("terminaut.commands").setup()
  return true
end

return M
