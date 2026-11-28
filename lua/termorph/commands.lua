local M = {}

local handlers = {}

function handlers.new(parts)
  if #parts > 0 then
    return nil, "usage: Termorph new"
  end
  return require("termorph").create()
end

for _, action in ipairs({ "show", "hide", "toggle" }) do
  handlers[action] = function(parts)
    if #parts > 0 then
      return nil, action .. " takes no arguments"
    end
    return require("termorph")[action]()
  end
end

function handlers.select(parts)
  local id = tonumber(parts[1])
  if not id or #parts ~= 1 then
    return nil, "usage: Termorph select {id}"
  end
  return require("termorph").select(id)
end

function handlers.rename(parts)
  local api = require("termorph")
  local id = tonumber(parts[1])
  if id then
    table.remove(parts, 1)
  else
    id = api.current()
  end
  if not id then
    return nil, "no current terminal"
  end
  return api.rename(id, table.concat(parts, " "))
end

function handlers.close(parts)
  local api = require("termorph")
  local id = tonumber(parts[1])
  if #parts > 1 or (#parts == 1 and not id) then
    return nil, "usage: Termorph close [id]"
  end
  id = id or api.current()
  if not id then
    return nil, "no current terminal"
  end
  return api.close(id)
end

function handlers.move(parts)
  local api = require("termorph")
  local id = tonumber(parts[1])
  if #parts == 1 then
    if not api.current() then
      return nil, "no current terminal"
    end
    if id then
      return api.move(api.current(), id)
    end
  elseif #parts == 2 and id and tonumber(parts[2]) then
    return api.move(id, tonumber(parts[2]))
  end
  return nil, "usage: Termorph move [id] {position}"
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
  vim.api.nvim_create_user_command("Termorph", function(args)
    local ok, err = run(args.args)
    if not ok then
      vim.notify(err, vim.log.levels.ERROR, { title = "Termorph" })
    end
  end, {
    nargs = "*",
    complete = function(arglead, cmdline)
      if #vim.split(vim.trim(cmdline), "%s+") <= 2 then
        local commands = vim.tbl_keys(handlers)
        table.sort(commands)
        return vim.tbl_filter(function(item)
          return item:find("^" .. vim.pesc(arglead)) ~= nil
        end, commands)
      end
      return {}
    end,
    desc = "Manage termorph terminals",
  })
end

return M
