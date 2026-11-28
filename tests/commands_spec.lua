---@module "luassert"

local term = require("termorph")
local helpers = require("helpers")

describe(":Termorph", function()
  local notify
  before_each(function()
    notify = vim.notify
    assert(term.setup({ shell = { default = { "sh" } }, auto_insert = false }))
  end)
  after_each(function()
    vim.notify = notify
    helpers.cleanup()
  end)

  it("completes available actions", function()
    assert.are.same({
      "close", "hide", "move", "new", "rename", "select", "show", "toggle",
    }, vim.fn.getcompletion("Termorph ", "cmdline"))
  end)

  it("creates and renames a terminal", function()
    vim.cmd("Termorph new")
    assert.are.equal("sh", term.list()[1].name)
    vim.cmd("Termorph rename server")
    assert.are.equal("server", term.list()[1].name)
    vim.cmd("Termorph close")
    assert.are.equal(0, #term.list())
  end)

  it("rejects arguments to new", function()
    local notify, message = vim.notify
    vim.notify = function(msg)
      message = msg
    end
    vim.cmd("Termorph new unexpected")
    vim.notify = notify
    assert.is_truthy(message:match("usage: Termorph new"))
    assert.are.equal(0, #term.list())
  end)

  it("reports invalid interactive arguments", function()
    local messages = {}
    vim.notify = function(msg)
      messages[#messages + 1] = msg
    end
    for _, command in ipairs({ "Termorph close invalid", "Termorph select", "Termorph move 1 invalid" }) do
      vim.cmd(command)
    end
    assert.are.equal(3, #messages)
  end)

  it("shows, hides, and toggles the panel", function()
    vim.cmd("Termorph new")
    local buf = term.list()[1].buf
    vim.cmd("Termorph hide")
    assert.are.equal(-1, vim.fn.bufwinid(buf))
    vim.cmd("Termorph show")
    assert.are_not.equal(-1, vim.fn.bufwinid(buf))
    vim.cmd("Termorph toggle")
    assert.are.equal(-1, vim.fn.bufwinid(buf))
  end)
end)
