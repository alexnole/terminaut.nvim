---@module "luassert"

local term = require("terminaut")
local config = require("terminaut.config")
local helpers = require("helpers")

describe("config", function()
  local notify
  before_each(function()
    notify = vim.notify
  end)
  after_each(function()
    vim.notify = notify
    helpers.cleanup()
  end)

  it("merges user options with defaults", function()
    assert(term.setup({ height = 8, sidebar = { width = 18 } }))
    assert.are.equal(8, config.opts.height)
    assert.are.equal(18, config.opts.sidebar.width)
    assert.are.equal("right", config.opts.sidebar.position)
    assert.is_nil(config.mappings)
  end)

  it("keeps the previous configuration when validation fails", function()
    assert(term.setup({ height = 8 }))
    local previous = config.opts
    local notify = vim.notify
    local message
    vim.notify = function(msg)
      message = msg
    end
    local ok, err = term.setup({ height = 0 })
    vim.notify = notify
    assert.is_nil(ok)
    assert.are.equal(err, message)
    assert.is_truthy(err:match("height"))
    assert.are.equal(previous, config.opts)
  end)

  it("rejects conflicting legacy mappings", function()
    local ok, err = config.setup({ keys = { hide = { "x" }, q = "hide" } })
    assert.is_nil(ok)
    assert.is_truthy(err:match("cannot configure both"))
  end)

  it("rejects duplicate, incomplete, and invalid mappings atomically", function()
    assert(term.setup({ shell = { default = { "sh" } } }))
    local previous = config.opts
    for _, case in ipairs({
      { { duplicate = { "q", "hide" } }, "duplicate key mapping" },
      { { custom = { "x" } }, "requires an action" },
      { { custom = { "x", "hide", invalid_option = true } }, "invalid key option" },
    }) do
      local ok, err = config.setup({ keys = case[1] })
      assert.is_nil(ok)
      assert.is_truthy(err:match(case[2]))
      assert.are.equal(previous, config.opts)
    end
  end)
end)
