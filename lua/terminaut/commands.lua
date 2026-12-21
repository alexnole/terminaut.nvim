local Terminaut = require("terminaut")

local M = {}

local handlers = {}
local registered = false

function handlers.new(parts)
  if #parts > 0 then
    return nil, "usage: Terminaut new"
  end
  return Terminaut.create()
end

for _, action in ipairs({ "show", "hide", "toggle" }) do
  handlers[action] = function(parts)
    if #parts > 0 then
      return nil, action .. " takes no arguments"
    end
    return Terminaut[action]()
  end
end

function handlers.layout(parts)
  if #parts == 0 or (#parts == 1 and parts[1] == "cycle") then
    return Terminaut.cycle_layout()
  end
  if #parts ~= 1 then
    return nil, "usage: Terminaut layout [cycle|horizontal|float]"
  end
  return Terminaut.set_layout(parts[1])
end

function handlers.sidebar(parts)
  if #parts == 0 or (#parts == 1 and parts[1] == "cycle") then
    return Terminaut.cycle_sidebar_position()
  end
  if #parts ~= 1 then
    return nil, "usage: Terminaut sidebar [cycle|left|right]"
  end
  return Terminaut.set_sidebar_position(parts[1])
end

function handlers.select(parts)
  local id = tonumber(parts[1])
  if not id or #parts ~= 1 then
    return nil, "usage: Terminaut select {id}"
  end
  return Terminaut.select(id)
end

local function open_file()
  local file = vim.fn.findfile(vim.fn.expand("<cfile>"), "**")
  if file == "" then
    vim.notify("No file under cursor", vim.log.levels.WARN, { title = "Terminaut" })
    return
  end
  Terminaut.hide()
  vim.schedule(function()
    vim.cmd.edit({ args = { file } })
  end)
end

function handlers.rename(parts)
  local id = tonumber(parts[1])
  if id then
    table.remove(parts, 1)
  else
    id = Terminaut.current()
  end
  if not id then
    return nil, "no current terminal"
  end
  return Terminaut.rename(id, table.concat(parts, " "))
end

function handlers.close(parts)
  local id = tonumber(parts[1])
  if #parts > 1 or (#parts == 1 and not id) then
    return nil, "usage: Terminaut close [id]"
  end
  id = id or Terminaut.current()
  if not id then
    return nil, "no current terminal"
  end
  return Terminaut.close(id)
end

function handlers.move(parts)
  local id = tonumber(parts[1])
  if #parts == 1 then
    local current = Terminaut.current()
    if not current then
      return nil, "no current terminal"
    end
    if id then
      return Terminaut.move(current, id)
    end
  elseif #parts == 2 and id then
    local position = tonumber(parts[2])
    if position and position % 1 == 0 then
      ---@cast position integer
      return Terminaut.move(id, position)
    end
  end
  return nil, "usage: Terminaut move [id] {position}"
end

local function run(args)
  local parts = vim.split(args, "%s+", { trimempty = true })
  local action = table.remove(parts, 1) or "toggle"
  local handler = handlers[action]
  if not handler then
    return nil, "unknown command " .. action
  end
  return handler(parts)
end

function M.setup()
  if registered then
    return
  end
  vim.api.nvim_create_user_command("Terminaut", function(args)
    local ok, err = run(args.args)
    if not ok then
      vim.notify(err, vim.log.levels.ERROR, { title = "Terminaut" })
    end
  end, {
    nargs = "*",
    complete = function(arglead, cmdline)
      local words = vim.split(vim.trim(cmdline), "%s+")
      if #words <= 2 then
        local commands = vim.tbl_keys(handlers)
        table.sort(commands)
        return vim.tbl_filter(function(item)
          return item:find("^" .. vim.pesc(arglead)) ~= nil
        end, commands)
      end
      if words[2] == "layout" and #words <= 3 then
        return vim.tbl_filter(function(item)
          return item:find("^" .. vim.pesc(arglead)) ~= nil
        end, { "cycle", "float", "horizontal" })
      end
      if words[2] == "sidebar" and #words <= 3 then
        return vim.tbl_filter(function(item)
          return item:find("^" .. vim.pesc(arglead)) ~= nil
        end, { "cycle", "left", "right" })
      end
      return {}
    end,
    desc = "Manage terminaut terminals",
  })
  vim.api.nvim_create_user_command("TerminautOpenFile", open_file, {
    desc = "Open the file under the terminal cursor",
  })
  registered = true
end

return M
