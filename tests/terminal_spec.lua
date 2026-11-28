---@module "luassert"

local term = require("terminaut")
local helpers = require("helpers")

describe("terminal", function()
  before_each(function()
    assert(term.setup({ shell = { default = { "sh" } }, auto_insert = false }))
  end)
  after_each(helpers.cleanup)

  it("creates distinct terminals and preserves jobs while hidden", function()
    local first = assert(term.create(nil, { name = "shell" }))
    local second = assert(term.create(nil, { name = "shell" }))
    assert.are_not.equal(first, second)
    local terminals = term.list()
    assert.are.equal(2, #terminals)
    term.hide()
    assert.are.equal(-1, vim.fn.jobwait({ terminals[1].job }, 0)[1])
    assert.is_true(vim.api.nvim_buf_is_valid(terminals[1].buf))
  end)

  it("runs commands with the requested directory and environment", function()
    local result = vim.fn.tempname()
    local id = assert(term.create({ "sh", "-c", 'printf "%s|%s" "$PWD" "$TERMINAUT_TEST" > "$TERMINAUT_RESULT"' }, {
      cwd = "/",
      env = { TERMINAUT_TEST = "works", TERMINAUT_RESULT = result },
    }))
    assert.is_true(vim.wait(3000, function()
      return term.list()[1].exited
    end))
    local terminal = term.list()[1]
    assert.are.equal(id, terminal.id)
    local output = vim.fn.readfile(result)
    vim.uv.fs_unlink(result)
    assert.are.same({ "/|works" }, output)
  end)

  it("reuses focus identities and distinguishes counts", function()
    assert(term.focus(nil, { cwd = "/", count = 3 }))
    local id = term.current()
    local buf = term.list()[1].buf
    assert(term.focus(nil, { cwd = "/", count = 3 }))
    assert.are.equal(-1, vim.fn.bufwinid(buf))
    assert(term.focus(nil, { cwd = "/", count = 3 }))
    assert.are.equal(id, term.current())
    assert(term.focus(nil, { cwd = "/", count = 4 }))
    assert.are.equal(2, #term.list())
  end)

  it("removes exited processes when auto_close is enabled", function()
    assert(term.create({ "sh", "-c", "exit 0" }, { auto_close = true }))
    assert.is_true(vim.wait(3000, function()
      return #term.list() == 0
    end))
  end)

  it("selects the remaining terminal when another auto-closes", function()
    local remaining = assert(term.create())
    assert(term.create({ "sh", "-c", "exit 0" }, { auto_close = true }))
    assert.is_true(vim.wait(3000, function()
      return #term.list() == 1
    end))
    assert.are.equal(remaining, term.current())
    assert.is_nil(helpers.sidebar())
    assert.are.equal(term.list()[1].buf, vim.api.nvim_get_current_buf())
  end)

  it("renames, reorders, selects, and closes terminals", function()
    local first = assert(term.create(nil, { name = "first" }))
    local first_buf = term.list()[1].buf
    local second = assert(term.create(nil, { name = "second" }))
    assert(term.rename(first, "server"))
    assert(term.move(first, 2))
    assert.are.equal(first, term.list()[2].id)
    assert(term.select(first))
    assert.are.equal(first, term.current())
    assert(term.close(first))
    assert.are.equal(second, term.current())
    assert.is_false(vim.api.nvim_buf_is_valid(first_buf))
  end)

  it("reports invalid names, positions, and ids without changing state", function()
    local id = assert(term.create())
    for _, name in ipairs({ "", "\n" }) do
      local ok, err = term.rename(id, name)
      assert.is_nil(ok)
      assert.is_truthy(err:match("name"))
    end
    local ok, err = term.create(nil, { name = "\n" })
    assert.is_nil(ok)
    assert.is_truthy(err:match("name"))
    ok, err = term.move(id, 0)
    assert.is_nil(ok)
    assert.is_truthy(err:match("position"))
    ok, err = term.close(9999)
    assert.is_nil(ok)
    assert.is_truthy(err:match("unknown terminal"))
    assert.are.equal(id, term.current())
    assert.are.equal(1, #term.list())
  end)

  it("retains an exited terminal and its status by default", function()
    local id = assert(term.create({ "sh", "-c", "exit 7" }))
    assert.is_true(vim.wait(3000, function()
      return term.list()[1].exited
    end))
    assert.are.equal(7, term.list()[1].status)
    assert.are.equal(id, term.current())
  end)

  it("honors global auto_close and per-terminal overrides", function()
    assert(term.setup({ shell = { default = { "sh" } }, auto_close = true }))
    assert(term.create({ "sh", "-c", "exit 0" }))
    assert.is_true(vim.wait(3000, function()
      return #term.list() == 0
    end))
    assert(term.create({ "sh", "-c", "exit 0" }, { auto_close = false }))
    assert.is_true(vim.wait(3000, function()
      return #term.list() == 1 and term.list()[1].exited
    end))
  end)

  it("removes externally wiped buffers", function()
    local id = assert(term.create())
    vim.api.nvim_buf_delete(term.list()[1].buf, { force = true })
    assert.is_true(vim.wait(1000, function()
      return #term.list() == 0
    end))
    local ok, err = term.select(id)
    assert.is_nil(ok)
    assert.is_truthy(err:match("unknown terminal"))
  end)

  it("restores state after shell or key setup failures", function()
    local original = assert(term.create())
    assert(term.setup({ shell = { default = { "/nonexistent/terminaut-shell" } } }))
    local id, err = term.create()
    assert.is_nil(id)
    assert.is_truthy(err:match("failed to start"))
    assert.are.equal(original, term.current())
    assert(term.setup({ shell = { default = { "sh" } } }))
    local keys = require("terminaut.keys")
    local setup = keys.setup_terminal
    keys.setup_terminal = function() error("simulated mapping failure") end
    id, err = term.create()
    keys.setup_terminal = setup
    assert.is_nil(id)
    assert.is_truthy(err:match("failed to configure terminal keys"))
    assert.are.equal(original, term.current())
    assert.are.equal(1, #term.list())
  end)

  it("names unnamed terminals after the configured shell", function()
    for _, shell in ipairs({ { "/bin/sh", "-i" }, "/bin/sh -i" }) do
      assert(term.setup({ shell = { default = shell } }))
      local id = assert(term.create())
      assert.are.equal("sh", term.list()[1].name)
      term.close(id)
    end
  end)

  it("distinguishes command, environment and focus from toggle", function()
    local opts = { cwd = "/", env = { TERMINAUT_ID = "one" }, count = 3 }
    assert(term.focus(nil, opts))
    local first = term.current()
    local editor = vim.fn.win_getid(vim.fn.winnr("k"))
    vim.api.nvim_set_current_win(editor)
    assert(term.focus(nil, opts))
    assert.are.equal(first, term.current())
    vim.api.nvim_set_current_win(editor)
    assert(term.toggle(nil, opts))
    assert.are.equal(-1, vim.fn.bufwinid(term.list()[1].buf))
    assert(term.toggle(nil, { cwd = "/", env = { TERMINAUT_ID = "two" }, count = 3 }))
    assert(term.focus({ "sh", "-c", "exit 0" }, { cwd = "/", count = 6 }))
    assert.are.equal(3, #term.list())
  end)

  it("reuses an exited command with the same identity", function()
    local cmd = { "sh", "-c", "exit 7" }
    assert(term.focus(cmd, { count = 6 }))
    local id = term.current()
    assert.is_true(vim.wait(3000, function()
      return term.list()[1].exited
    end))
    assert(term.focus(cmd, { count = 6 }))
    assert(term.focus(cmd, { count = 6 }))
    assert.are.equal(id, term.current())
    assert.are.equal(1, #term.list())
  end)

  it("loads terminal state without loading the UI", function()
    local child = require("mini.test").new_child_neovim()
    child.start()
    local ok, err = pcall(function()
      child.lua("vim.opt.rtp:prepend(...)", { vim.fn.getcwd() })
      child.lua([[require("terminaut.terminal")]])
      assert.is_true(child.lua_get('package.loaded["terminaut.ui"] == nil'))
    end)
    child.stop()
    if not ok then
      error(err)
    end
  end)
end)
