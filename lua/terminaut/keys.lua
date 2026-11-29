local M = {}

local actions = {}
local key_options = {
  mode = true, desc = true, expr = true, silent = true, nowait = true, remap = true, replace_keycodes = true,
}
local double_escape_ns = 200 * 1e6

--- Merge user key specs with defaults, including legacy action names.
---@param defaults table
---@param keys? table
---@return table? keys
---@return string? err
function M.merge(defaults, keys)
  keys = vim.deepcopy(keys or {})
  for old, new in pairs({ hide = "q", open_file = "gf" }) do
    if keys[old] ~= nil then
      if keys[new] ~= nil then
        return nil, ("cannot configure both %s and %s"):format(old, new)
      end
      local spec = keys[old]
      if type(spec) == "table" and spec[2] == nil then
        spec[2] = old
      end
      keys[new], keys[old] = spec, nil
    end
  end
  local merged = vim.deepcopy(defaults)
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

function actions.term_normal(ctx)
  local now = vim.uv.hrtime()
  if ctx.last_escape and now - ctx.last_escape < double_escape_ns then
    ctx.last_escape = nil
    return "<C-\\><C-n>"
  end
  ctx.last_escape = now
  return "<Esc>"
end

function actions.hide()
  require("terminaut.ui").hide()
end

function actions.open_file()
  local file = vim.fn.findfile(vim.fn.expand("<cfile>"), "**")
  if file == "" then
    vim.notify("No file under cursor", vim.log.levels.WARN, { title = "Terminaut" })
    return
  end
  require("terminaut.ui").hide()
  vim.schedule(function()
    vim.cmd.edit({ args = { file } })
  end)
end

local function normalize(name, spec)
  if type(name) ~= "string" then
    return nil, "invalid key mapping: " .. tostring(name)
  end
  if type(spec) == "string" or type(spec) == "function" then
    return { name, spec }
  end
  if type(spec) ~= "table" then
    return nil, "invalid key mapping: " .. name
  end
  spec = vim.deepcopy(spec)
  if spec[2] == nil then
    if actions[name] then
      spec[2] = name -- legacy named mapping: { lhs, mode = ... }
    elseif actions[spec[1]] then
      spec[1], spec[2] = name, spec[1]
    else
      return nil, "custom key requires an action: " .. name
    end
  end
  return spec
end

local function validate(name, spec, seen)
  if type(spec[1]) ~= "string" or spec[1] == "" then
    return nil, "key must be a nonempty string: " .. name
  end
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

---@param keys table
---@return table[]? mappings
---@return string? err
function M.resolve(keys)
  local mappings, seen = {}, {}
  local names = vim.tbl_keys(keys)
  table.sort(names, function(a, b)
    return tostring(a) < tostring(b)
  end)
  for _, name in ipairs(names) do
    if keys[name] ~= false then
      local spec, err = normalize(name, keys[name])
      if not spec then
        return nil, err
      end
      local ok
      ok, err = validate(name, spec, seen)
      if not ok then
        return nil, err
      end
      mappings[#mappings + 1] = spec
    end
  end
  return mappings
end

---@param terminal terminaut.Terminal
function M.setup_terminal(terminal)
  local Config = require("terminaut.config")
  local mappings = assert(M.resolve(Config.opts.keys))
  local ctx = { id = terminal.id, buf = terminal.buf }
  vim.api.nvim_create_autocmd("TermLeave", {
    buffer = terminal.buf,
    callback = function()
      ctx.last_escape = nil
    end,
  })

  for _, spec in ipairs(mappings) do
    local opts = vim.deepcopy(spec)
    opts[1], opts[2], opts.mode = nil, nil, nil
    opts.buffer = terminal.buf
    opts.silent = opts.silent ~= false
    local action = spec[2]
    if type(action) == "string" and actions[action] then
      action = actions[action]
    end
    if type(action) == "function" then
      local fn = action
      action = function()
        return fn(ctx)
      end
    end
    vim.keymap.set(spec.mode or "n", spec[1], action, opts)
  end
end

---@param buf integer
---@param win integer
---@param select_line fun(mouse?: boolean)
function M.setup_sidebar(buf, win, select_line)
  local function current_terminal()
    return require("terminaut.terminal").list()[vim.api.nvim_win_get_cursor(win)[1]]
  end
  vim.keymap.set("n", "a", function()
    require("terminaut.ui").new_terminal(0, 0, "l")
  end, { buffer = buf, silent = true, desc = "Create default terminal" })
  vim.keymap.set("n", "A", function()
    require("terminaut.ui").new_terminal(0, 0, "r")
  end, { buffer = buf, silent = true, desc = "Pick terminal shell" })
  vim.keymap.set("n", "r", function()
    local terminal = current_terminal()
    if not terminal then return end
    vim.ui.input({ prompt = "Rename terminal: ", default = terminal.name }, function(name)
      if name == nil then return end
      local ok, err = require("terminaut.terminal").rename(terminal.id, name)
      if not ok then
        vim.notify(err, vim.log.levels.ERROR, { title = "Terminaut" })
      end
    end)
  end, { buffer = buf, silent = true, desc = "Rename terminal" })
  vim.keymap.set("n", "d", function()
    local terminal = current_terminal()
    if not terminal then return end
    local Terminal = require("terminaut.terminal")
    local function close()
      if Terminal.get(terminal.id) then
        Terminal.close(terminal.id)
      end
    end
    if Terminal.has_child_process(terminal.id) then
      vim.ui.select({ "Yes", "No" }, {
        prompt = ("Close %s? A process is still running"):format(terminal.name),
      }, function(choice)
        if choice == "Yes" then close() end
      end)
    else
      close()
    end
  end, { buffer = buf, silent = true, desc = "Delete terminal" })
  vim.keymap.set("n", "<CR>", select_line, { buffer = buf, silent = true, desc = "Select terminal" })
  vim.keymap.set("n", "<LeftMouse>", function()
    local mouse = vim.fn.getmousepos()
    if mouse.winid ~= win or mouse.line < 1 then
      vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes("<LeftMouse>", true, false, true), "n", false)
      return
    end
    vim.api.nvim_win_set_cursor(win, { mouse.line, 0 })
  end, { buffer = buf, silent = true, desc = "Select sidebar row" })
  vim.keymap.set("n", "<2-LeftMouse>", function()
    local mouse = vim.fn.getmousepos()
    if mouse.winid ~= win or mouse.line < 1 then
      vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes("<2-LeftMouse>", true, false, true), "n", false)
      return
    end
    vim.api.nvim_win_set_cursor(win, { mouse.line, 0 })
    select_line(true)
  end, { buffer = buf, silent = true, desc = "Open terminal" })
end

return M
