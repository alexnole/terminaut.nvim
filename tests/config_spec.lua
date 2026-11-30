---@module 'luassert'

local Config = require("terminaut.config")
local Support = require("support")
local Terminaut = require("terminaut")

local notify
local original_notify = vim.notify

describe("config", function()
  before_each(function()
    Support.cleanup()
    rawset(vim, "notify", original_notify)
    notify = original_notify
  end)
  it("merges user options with defaults", function()
    assert.is_nil(Terminaut.setup({ height = 8, sidebar = { width = 18 } }))
    assert.are.equal(8, Config.opts.height)
    assert.are.equal(18, Config.opts.sidebar.width)
    assert.are.equal("right", Config.opts.sidebar.position)
    assert.is_true(Config.opts.start_insert)
    assert.is_true(Config.opts.auto_insert)
    assert.is_true(Config.opts.auto_close)
  end)

  it("keeps the previous configuration when validation fails", function()
    Terminaut.setup({ height = 8 })
    local previous = Config.opts
    local saved_notify = vim.notify
    local message
    rawset(vim, "notify", function(msg)
      message = msg
    end)
    Terminaut.setup({ height = 0 })
    rawset(vim, "notify", saved_notify)
    assert.is_truthy(message:match("height"))
    assert.are.equal(previous, Config.opts)
  end)

  it("rejects duplicate and invalid mappings", function()
    Terminaut.setup({ shell = { "sh" } })
    local previous = Config.opts
    for _, case in ipairs({
      { { first = { "x", "hide" }, second = { "x", "open_file" } }, "duplicate key mapping" },
      { { custom = { "x" } }, "key action must be a function or string" },
      { { custom = { "x", "missing" } }, "unknown key action" },
      { { custom = { "x", "hide", invalid_option = true } }, "invalid key option" },
    }) do
      local message
      rawset(vim, "notify", function(msg)
        message = msg
      end)
      Config.setup({ keys = case[1] })
      rawset(vim, "notify", notify)
      assert.is_truthy(message:match(case[2]))
      assert.are.equal(previous, Config.opts)
    end
  end)

  it("merges named mappings and allows disabling defaults", function()
    Terminaut.setup({
      keys = {
        hide = { "<leader>q", "hide", mode = "n" },
        open_file = false,
      },
    })
    assert.are.equal("<leader>q", Config.opts.keys.hide[1])
    assert.are.equal("hide", Config.opts.keys.hide[2])
    assert.are.equal("n", Config.opts.keys.hide.mode)
    assert.is_false(Config.opts.keys.open_file)
    local mappings = assert(Config.resolve_keys(Config.opts.keys))
    assert.are.equal(2, #mappings)
  end)
end)
