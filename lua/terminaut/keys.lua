local Config = require("terminaut.config")

local M = {}
local Actions = {}
local double_escape_ns = 200 * 1e6

function Actions.term_normal(ctx)
  local now = vim.uv.hrtime()
  if ctx.last_escape and now - ctx.last_escape < double_escape_ns then
    ctx.last_escape = nil
    return "<C-\\><C-n>"
  end
  ctx.last_escape = now
  return "<Esc>"
end

-- Keep key setup independent of the UI modules; setup registers these Ex commands.
function Actions.hide()
  vim.cmd("Terminaut hide")
end

function Actions.open_file()
  vim.cmd("TerminautOpenFile")
end

for direction in ("hjkl"):gmatch(".") do
  local dir = direction
  Actions["nav_" .. direction] = function()
    if (dir == "h" or dir == "l") and vim.api.nvim_get_mode().mode:sub(1, 1) == "n" then
      vim.schedule(function()
        if not require("terminaut.panel").navigate(dir) then
          vim.cmd.wincmd(dir)
        end
      end)
      return ""
    end
    if vim.api.nvim_win_get_config(0).relative ~= "" then
      return "<C-" .. dir .. ">"
    end
    vim.schedule(function()
      vim.cmd.wincmd(dir)
    end)
    return ""
  end
end

---@param terminal terminaut.Terminal
function M.setup_terminal(terminal)
  local mappings = assert(Config.resolve_keys(Config.opts.keys))
  ---@type terminaut.KeyContext
  local ctx = { id = terminal.id, buf = terminal.buf }
  vim.api.nvim_create_autocmd("TermLeave", {
    buffer = terminal.buf,
    callback = function()
      ctx.last_escape = nil
    end,
  })

  for _, spec in ipairs(mappings) do
    ---@type vim.keymap.set.Opts
    local opts = {
      buffer = terminal.buf,
      desc = spec.desc,
      expr = spec.expr,
      nowait = spec.nowait,
      remap = spec.remap,
      replace_keycodes = spec.replace_keycodes,
      silent = spec.silent ~= false,
    }
    local action = spec[2]
    if type(action) == "string" and Actions[action] then
      action = Actions[action]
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

return M
