local M = {}

setmetatable(M, {
  __index = function(t, k)
    t[k] = require("termorph" .. k)
    return rawget(t, k)
  end
})

_G.Termorph = M

function M.setup(opts)
  vim.notify("Hello, world!", vim.log.levels.INFO, opts)
end

return M
