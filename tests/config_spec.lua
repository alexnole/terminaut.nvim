---@module 'luassert'

local Config = require("terminaut.config")
local Support = require("support")
local Terminaut = require("terminaut")

local original_notify = vim.notify

describe("config", function()
  before_each(function()
    Support.cleanup()
    rawset(vim, "notify", original_notify)
  end)
  it("merges user options with defaults", function()
    assert.is_true(Terminaut.setup({ height = 8, sidebar = { width = 18 } }))
    assert.are.equal(8, Config.opts.height)
    assert.are.equal("horizontal", Config.opts.layout)
    assert.are.equal(18, Config.opts.sidebar.width)
    assert.are.equal("right", Config.opts.sidebar.position)
    assert.is_true(Config.opts.start_insert)
    assert.is_true(Config.opts.auto_insert)
    assert.is_true(Config.opts.auto_close)
  end)

  it("accepts the floating layout and rejects unknown layouts", function()
    assert.is_true(Terminaut.setup({ layout = "float", float = { width = 0.6, height = 12, border = "double" } }))
    assert.are.equal("float", Config.opts.layout)
    assert.are.equal(0.6, Config.opts.float.width)
    assert.are.equal(12, Config.opts.float.height)
    assert.are.equal("double", Config.opts.float.border)
    local previous = Config.opts
    for _, options in ipairs({
      { layout = "vertical" },
      { float = { width = 1.5 } },
      { float = { height = 0 } },
      { float = { border = "invalid" } },
    }) do
      local ok, message = Terminaut.setup(options)
      assert.is_nil(ok)
      assert.is_truthy(message:match("layout") or message:match("float"))
      assert.are.equal(previous, Config.opts)
    end
  end)

  it("keeps the previous configuration when validation fails", function()
    assert.is_true(Terminaut.setup({ height = 8 }))
    local previous = Config.opts
    local ok, message = Terminaut.setup({ height = 0 })
    assert.is_nil(ok)
    assert.is_truthy(message:match("height"))
    assert.are.equal(previous, Config.opts)
  end)

  it("allows empty command arguments but requires a nonempty executable", function()
    assert.is_true(Terminaut.setup({ shell = { "sh", "", "argument" } }))
    local ok, err = Terminaut.setup({ shell = { "", "argument" } })
    assert.is_nil(ok)
    assert.is_truthy(err:match("shell must be a nonempty"))
  end)

  it("rejects duplicate and invalid mappings", function()
    Terminaut.setup({ shell = { "sh" } })
    local previous = Config.opts
    for _, case in ipairs({
      { { first = { "x", "hide" }, second = { "x", "open_file" } }, "duplicate key mapping" },
      { { custom = { "x" } }, "key action must be a function or string" },
      { { custom = { "x", "missing" } }, "unknown key action" },
      { { custom = { "x", "hide", invalid_option = true } }, "invalid key option" },
      { { custom = { "x", "hide", mode = "invalid" } }, "key mode must be n or t" },
    }) do
      local ok, message = Config.setup({ keys = case[1] })
      assert.is_nil(ok)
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

  it("accepts navigation actions without enabling them by default", function()
    Terminaut.setup()
    assert.is_nil(Config.opts.keys.nav_h)
    assert.is_nil(Config.opts.keys.nav_j)
    assert.is_nil(Config.opts.keys.nav_k)
    assert.is_nil(Config.opts.keys.nav_l)
    assert.is_true(Terminaut.setup({
      keys = {
        nav_h = { "<C-h>", "nav_h", mode = "t", expr = true },
        nav_j = { "<C-j>", "nav_j", mode = "t", expr = true },
        nav_k = { "<C-k>", "nav_k", mode = "t", expr = true },
        nav_l = { "<C-l>", "nav_l", mode = "t", expr = true },
      },
    }))
    assert.are.equal(7, #assert(Config.resolve_keys(Config.opts.keys)))
  end)
end)
