---@module 'luassert'

local Support = require("support")
local Terminaut = require("terminaut")

local original_notify = vim.notify

describe(":Terminaut", function()
  before_each(function()
    Support.cleanup()
    rawset(vim, "notify", original_notify)
    Terminaut.setup({ shell = { "sh" }, auto_insert = false })
  end)
  it("completes available actions", function()
    assert.are.same({
      "close",
      "hide",
      "layout",
      "move",
      "new",
      "rename",
      "select",
      "show",
      "sidebar",
      "toggle",
    }, vim.fn.getcompletion("Terminaut ", "cmdline"))
  end)

  it("creates and renames a terminal", function()
    vim.cmd("Terminaut new")
    assert.are.equal("sh", Terminaut.list()[1].name)
    vim.cmd("Terminaut rename server")
    assert.are.equal("server", Terminaut.list()[1].name)
    vim.cmd("Terminaut close")
    assert.are.equal(0, #Terminaut.list())
  end)

  it("rejects arguments to new", function()
    local saved_notify = vim.notify
    local message
    rawset(vim, "notify", function(msg)
      message = msg
    end)
    vim.cmd("Terminaut new unexpected")
    rawset(vim, "notify", saved_notify)
    assert.is_truthy(message:match("usage: Terminaut new"))
    assert.are.equal(0, #Terminaut.list())
  end)

  it("reports invalid interactive arguments", function()
    local messages = {}
    rawset(vim, "notify", function(msg)
      messages[#messages + 1] = msg
    end)
    for _, command in ipairs({ "Terminaut close invalid", "Terminaut select", "Terminaut move 1 invalid" }) do
      vim.cmd(command)
    end
    assert.are.equal(3, #messages)
  end)

  it("shows, hides, and toggles the panel", function()
    vim.cmd("Terminaut new")
    local buf = Terminaut.list()[1].buf
    vim.cmd("Terminaut hide")
    assert.are.equal(-1, vim.fn.bufwinid(buf))
    vim.cmd("Terminaut show")
    assert.are_not.equal(-1, vim.fn.bufwinid(buf))
    vim.cmd("Terminaut toggle")
    assert.are.equal(-1, vim.fn.bufwinid(buf))
  end)

  it("cycles the layout through the interactive command", function()
    assert.are.equal("horizontal", require("terminaut.config").opts.layout)
    vim.cmd("Terminaut layout")
    assert.are.equal("float", require("terminaut.config").opts.layout)
    vim.cmd("Terminaut layout cycle")
    assert.are.equal("horizontal", require("terminaut.config").opts.layout)
  end)

  it("sets and cycles the sidebar position", function()
    local config = require("terminaut.config")
    assert.are.equal("right", config.opts.sidebar.position)
    vim.cmd("Terminaut sidebar left")
    assert.are.equal("left", config.opts.sidebar.position)
    vim.cmd("Terminaut sidebar")
    assert.are.equal("right", config.opts.sidebar.position)
    vim.cmd("Terminaut sidebar cycle")
    assert.are.equal("left", config.opts.sidebar.position)
  end)

  it("changes the layout while the terminal panel is visible", function()
    vim.cmd("Terminaut new")
    local terminal_buf = Terminaut.list()[1].buf
    vim.cmd("Terminaut layout float")
    assert.are.equal("float", require("terminaut.config").opts.layout)
    local windows = vim.fn.win_findbuf(terminal_buf)
    local floating = false
    for _, win in ipairs(windows) do
      floating = floating or vim.api.nvim_win_get_config(win).relative == "editor"
    end
    assert.is_true(floating)
    vim.cmd("Terminaut layout horizontal")
    windows = vim.fn.win_findbuf(terminal_buf)
    local split = false
    for _, win in ipairs(windows) do
      split = split or vim.api.nvim_win_get_config(win).relative == ""
    end
    assert.is_true(split)
  end)
end)
