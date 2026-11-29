---@module 'luassert'

local Terminaut = require("terminaut")
local Config = require("terminaut.config")
local Support = require("support")

describe("config", function()
  local notify
  before_each(function()
    notify = vim.notify
  end)
  after_each(function()
    vim.notify = notify
    Support.cleanup()
  end)

  it("merges user options with defaults", function()
    assert(Terminaut.setup({ height = 8, sidebar = { width = 18 } }))
    assert.are.equal(8, Config.opts.height)
    assert.are.equal(18, Config.opts.sidebar.width)
    assert.are.equal("right", Config.opts.sidebar.position)
  end)

  it("keeps the previous configuration when validation fails", function()
    assert(Terminaut.setup({ height = 8 }))
    local previous = Config.opts
    local notify = vim.notify
    local message
    vim.notify = function(msg)
      message = msg
    end
    local ok, err = Terminaut.setup({ height = 0 })
    vim.notify = notify
    assert.is_nil(ok)
    assert.are.equal(err, message)
    assert.is_truthy(err:match("height"))
    assert.are.equal(previous, Config.opts)
  end)

  it("rejects conflicting legacy mappings", function()
    local ok, err = Config.setup({ keys = { hide = { "x" }, q = "hide" } })
    assert.is_nil(ok)
    assert.is_truthy(err:match("cannot configure both"))
  end)

  it("rejects duplicate, incomplete, and invalid mappings atomically", function()
    assert(Terminaut.setup({ shell = { default = { "sh" } } }))
    local previous = Config.opts
    for _, case in ipairs({
      { { duplicate = { "q", "hide" } }, "duplicate key mapping" },
      { { custom = { "x" } }, "requires an action" },
      { { custom = { "x", "hide", invalid_option = true } }, "invalid key option" },
    }) do
      local ok, err = Config.setup({ keys = case[1] })
      assert.is_nil(ok)
      assert.is_truthy(err:match(case[2]))
      assert.are.equal(previous, Config.opts)
    end
  end)
end)
