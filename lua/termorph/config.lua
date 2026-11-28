local M = {}

---@type termorph.Config
local defaults = {
  height = 15,
  auto_insert = true,
  auto_close = false,
  sidebar = { position = "right", width = 24 },
  keys = {
    term_normal = { "<Esc>", "term_normal", mode = "t", expr = true, desc = "Double escape to normal mode" },
    q = "hide",
    gf = "open_file",
  },
}

M.opts = vim.deepcopy(defaults)

---@param opts? termorph.Config
---@return boolean? ok
---@return string? err
function M.setup(opts)
  opts = vim.deepcopy(opts or {})
  local Keys = require("termorph.keys")
  local keys, err = Keys.merge(defaults.keys, opts.keys)
  if not keys then
    return nil, err
  end
  opts.keys = nil
  local merged = vim.tbl_deep_extend("force", vim.deepcopy(defaults), opts)
  merged.keys = keys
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
