---@module 'luassert'

local MiniTest = package.loaded["mini.test"]
local Support = require("support")
local Terminaut = require("terminaut")

local function shell_profiles()
  local profiles
  require("terminaut.profiles").shell_profiles(function(result)
    profiles = result
  end)
  assert.is_true(vim.wait(2000, function()
    return profiles ~= nil
  end))
  return profiles
end

local function setup_test()
  Terminaut.setup({ shell = { "sh" }, auto_insert = false })
end

describe("terminal lifecycle", function()
  before_each(function()
    Support.cleanup()
    setup_test()
  end)
  it("creates distinct terminals and preserves jobs while hidden", function()
    local first = assert(Terminaut.create(nil, { name = "shell" }))
    local second = assert(Terminaut.create(nil, { name = "shell" }))
    assert.are_not.equal(first, second)
    local terminals = Terminaut.list()
    assert.are.equal(2, #terminals)
    Terminaut.hide()
    assert.are.equal(-1, vim.fn.jobwait({ terminals[1].job }, 0)[1])
    assert.is_true(vim.api.nvim_buf_is_valid(terminals[1].buf))
  end)

  it("restores the selected terminal when toggling the panel", function()
    local first = assert(Terminaut.create(nil, { name = "first" }))
    local second = assert(Terminaut.create(nil, { name = "second" }))

    for _, id in ipairs({ first, second }) do
      assert(Terminaut.select(id))
      assert.are.equal(id, Terminaut.current())
      local terminal
      for _, entry in ipairs(Terminaut.list()) do
        if entry.id == id then
          terminal = entry
          break
        end
      end
      assert(terminal)
      assert(Terminaut.toggle())
      assert.are.equal(-1, vim.fn.bufwinid(terminal.buf))
      assert(Terminaut.toggle())
      assert.are.equal(id, Terminaut.current())
      assert.are.equal(terminal.buf, vim.api.nvim_get_current_buf())
    end
  end)

  it("runs commands with the requested directory and environment", function()
    local result = vim.fn.tempname()
    ---@type terminaut.CreateOpts
    local opts = {
      cwd = "/",
      env = { TERMINAUT_TEST = "works", TERMINAUT_RESULT = result },
      auto_close = false,
    }
    local id =
      assert(Terminaut.create({ "sh", "-c", 'printf "%s|%s" "$PWD" "$TERMINAUT_TEST" > "$TERMINAUT_RESULT"' }, opts))
    assert.is_true(vim.wait(3000, function()
      return Terminaut.list()[1].exited
    end))
    local terminal = Terminaut.list()[1]
    assert.are.equal(id, terminal.id)
    local output = vim.fn.readfile(result)
    vim.uv.fs_unlink(result)
    assert.are.same({ "/|works" }, output)
  end)

  it("reuses focus identities and distinguishes counts", function()
    assert(Terminaut.focus(nil, { cwd = "/", count = 3 }))
    local id = Terminaut.current()
    local buf = Terminaut.list()[1].buf
    assert(Terminaut.focus(nil, { cwd = "/", count = 3 }))
    assert.are.equal(-1, vim.fn.bufwinid(buf))
    assert(Terminaut.focus(nil, { cwd = "/", count = 3 }))
    assert.are.equal(id, Terminaut.current())
    assert(Terminaut.focus(nil, { cwd = "/", count = 4 }))
    assert.are.equal(2, #Terminaut.list())
  end)

  it("focuses or hides the last selected terminal when called without arguments", function()
    local first = assert(Terminaut.create(nil, { name = "first" }))
    local second = assert(Terminaut.create(nil, { name = "second" }))

    assert(Terminaut.select(first))
    vim.api.nvim_set_current_win(vim.fn.win_getid(vim.fn.winnr("k")))
    assert(Terminaut.focus())
    assert.are.equal(first, Terminaut.current())
    assert.are.equal(Terminaut.list()[1].buf, vim.api.nvim_get_current_buf())

    assert(Terminaut.focus())
    assert.are.equal(-1, vim.fn.bufwinid(Terminaut.list()[1].buf))
    assert.are.equal(first, Terminaut.current())

    assert(Terminaut.select(second))
    vim.api.nvim_set_current_win(vim.fn.win_getid(vim.fn.winnr("k")))
    assert(Terminaut.focus())
    assert.are.equal(second, Terminaut.current())
    assert.are.equal(Terminaut.list()[2].buf, vim.api.nvim_get_current_buf())
  end)

  it("removes exited processes when auto_close is enabled", function()
    assert(Terminaut.create({ "sh", "-c", "exit 0" }, { auto_close = true }))
    assert.is_true(vim.wait(3000, function()
      return #Terminaut.list() == 0
    end))
  end)

  it("selects the remaining terminal when another auto-closes", function()
    local remaining = assert(Terminaut.create())
    assert(Terminaut.create({ "sh", "-c", "exit 0" }, { auto_close = true }))
    assert.is_true(vim.wait(3000, function()
      return #Terminaut.list() == 1
    end))
    assert.are.equal(remaining, Terminaut.current())
    assert.is_nil(Support.sidebar())
    assert.are.equal(Terminaut.list()[1].buf, vim.api.nvim_get_current_buf())
  end)

  it("renames, reorders, selects, and closes terminals", function()
    local first = assert(Terminaut.create(nil, { name = "first" }))
    local first_buf = Terminaut.list()[1].buf
    local second = assert(Terminaut.create(nil, { name = "second" }))
    assert(Terminaut.rename(first, "server"))
    assert(Terminaut.move(first, 2))
    assert.are.equal(first, Terminaut.list()[2].id)
    assert(Terminaut.select(first))
    assert.are.equal(first, Terminaut.current())
    assert(Terminaut.close(first))
    assert.are.equal(second, Terminaut.current())
    assert.is_false(vim.api.nvim_buf_is_valid(first_buf))
  end)

  it("reports invalid names, positions, and ids without changing state", function()
    local id = assert(Terminaut.create())
    for _, name in ipairs({ "", "\n" }) do
      local renamed, rename_err = Terminaut.rename(id, name)
      assert.is_nil(renamed)
      assert.is_truthy(rename_err and rename_err:match("name"))
    end
    local created, create_err = Terminaut.create(nil, { name = "\n" })
    assert.is_nil(created)
    assert.is_truthy(create_err and create_err:match("name"))
    local moved, move_err = Terminaut.move(id, 0)
    assert.is_nil(moved)
    assert.is_truthy(move_err and move_err:match("position"))
    local closed, close_err = Terminaut.close(9999)
    assert.is_nil(closed)
    assert.is_truthy(close_err and close_err:match("unknown terminal"))
    assert.are.equal(id, Terminaut.current())
    assert.are.equal(1, #Terminaut.list())
  end)

  it("validates terminal options and returns isolated list snapshots", function()
    local id = assert(Terminaut.create())
    for _, opts in ipairs({
      true,
      { cwd = false },
      { env = { INVALID = 1 } },
      { count = 0 },
      { auto_close = "yes" },
    }) do
      local created, err = Terminaut.create(nil, opts)
      assert.is_nil(created)
      assert.is_truthy(err)
    end
    local snapshot = Terminaut.list()
    snapshot[1].name = "changed"
    assert.are.equal(id, Terminaut.current())
    assert.are.equal("sh", Terminaut.list()[1].name)
    assert.is_nil(Terminaut.list()[1].identity)
  end)

  it("uses the effective shell in terminal identity and captures options at creation", function()
    Terminaut.setup({ shell = { "sh" }, auto_insert = true })
    assert(Terminaut.focus(nil, { cwd = "/", count = 11 }))
    local first = Terminaut.current()
    local terminals = require("terminaut.terminals")
    assert.is_true(terminals.get(first).options.auto_insert)

    Terminaut.setup({ shell = { "bash" }, auto_insert = false })
    assert(Terminaut.focus(nil, { cwd = "/", count = 11 }))
    assert.are_not.equal(first, Terminaut.current())
    assert.is_true(terminals.get(first).options.auto_insert)
    assert.is_false(terminals.get(Terminaut.current()).options.auto_insert)
  end)

  it("does not change an exited terminal name from a late process result", function()
    local id = assert(Terminaut.create({ "sh", "-c", "exit 0" }, { auto_close = false }))
    assert.is_true(vim.wait(3000, function()
      return Terminaut.list()[1].exited
    end))
    local terminal = require("terminaut.terminals").get(id)
    local finished_name = terminal.name
    assert.is_false(terminal:update_process_name("late-process"))
    assert.are.equal(finished_name, terminal.name)
  end)

  it("retains an exited terminal and its status when auto_close is disabled", function()
    local id = assert(Terminaut.create({ "sh", "-c", "exit 7" }, { auto_close = false }))
    assert.is_true(vim.wait(3000, function()
      return Terminaut.list()[1].exited
    end))
    assert.are.equal(7, Terminaut.list()[1].status)
    assert.are.equal(id, Terminaut.current())
  end)

  it("honors global auto_close and per-terminal overrides", function()
    Terminaut.setup({ shell = { "sh" }, auto_close = true })
    assert(Terminaut.create({ "sh", "-c", "exit 0" }))
    assert.is_true(vim.wait(3000, function()
      return #Terminaut.list() == 0
    end))
    assert(Terminaut.create({ "sh", "-c", "exit 0" }, { auto_close = false }))
    assert.is_true(vim.wait(3000, function()
      return #Terminaut.list() == 1 and Terminaut.list()[1].exited
    end))
  end)

  it("removes externally wiped buffers", function()
    local id = assert(Terminaut.create())
    local terminal = Terminaut.list()[1]
    vim.api.nvim_buf_delete(terminal.buf, { force = true })
    assert.is_true(vim.wait(1000, function()
      return #Terminaut.list() == 0
    end))
    assert.is_true(vim.wait(1000, function()
      return vim.fn.jobwait({ terminal.job }, 0)[1] ~= -1
    end))
    local ok, err = Terminaut.select(id)
    assert.is_nil(ok)
    assert.is_truthy(err and err:match("unknown terminal"))
  end)

  it("restores state after shell or key setup failures", function()
    local original = assert(Terminaut.create())
    Terminaut.setup({ shell = { "/nonexistent/terminaut-shell" } })
    local id, err = Terminaut.create()
    assert.is_nil(id)
    assert.is_truthy(err and err:match("failed to start"))
    assert.are.equal(original, Terminaut.current())
    Terminaut.setup({ shell = { "sh" } })
    local keys = require("terminaut.keys")
    local setup = keys.setup_terminal
    local create_buf = vim.api.nvim_create_buf
    local failed_buf
    rawset(vim.api, "nvim_create_buf", function(...)
      failed_buf = create_buf(...)
      return failed_buf
    end)
    rawset(keys, "setup_terminal", function()
      error("simulated mapping failure")
    end)
    id, err = Terminaut.create()
    rawset(keys, "setup_terminal", setup)
    rawset(vim.api, "nvim_create_buf", create_buf)
    assert.is_nil(id)
    assert.is_truthy(err and err:match("failed to configure terminal keys"))
    assert.is_false(vim.api.nvim_buf_is_valid(failed_buf))
    assert.are.equal(original, Terminaut.current())
    assert.are.equal(1, #Terminaut.list())
  end)

  it("names unnamed terminals after the configured shell", function()
    for _, shell in ipairs({ { "/bin/sh", "-i" }, "/bin/sh -i" }) do
      Terminaut.setup({ shell = shell })
      local id = assert(Terminaut.create())
      assert.are.equal("sh", Terminaut.list()[1].name)
      Terminaut.close(id)
    end
  end)

  it("distinguishes command, environment and focus from toggle", function()
    ---@type terminaut.CreateOpts
    local opts = { cwd = "/", env = { TERMINAUT_ID = "one" }, count = 3 }
    assert(Terminaut.focus(nil, opts))
    local first = Terminaut.current()
    local editor = vim.fn.win_getid(vim.fn.winnr("k"))
    vim.api.nvim_set_current_win(editor)
    assert(Terminaut.focus(nil, opts))
    assert.are.equal(first, Terminaut.current())
    vim.api.nvim_set_current_win(editor)
    assert(Terminaut.toggle(nil, opts))
    assert.are.equal(-1, vim.fn.bufwinid(Terminaut.list()[1].buf))
    assert(Terminaut.toggle(nil, { cwd = "/", env = { TERMINAUT_ID = "two" }, count = 3 }))
    assert(Terminaut.focus({ "sh", "-c", "exit 0" }, { cwd = "/", count = 6 }))
    assert.are.equal(3, #Terminaut.list())
  end)

  it("keeps shell-string and direct-list commands as distinct identities", function()
    Terminaut.setup({ shell = { "sh" }, start_insert = false, auto_insert = false, auto_close = false })
    assert(Terminaut.focus("sh", { count = 13 }))
    local shell_command_id = Terminaut.current()
    assert(Terminaut.focus({ "sh" }, { count = 13 }))
    local argv_command_id = Terminaut.current()
    assert.are_not.equal(shell_command_id, argv_command_id)
    assert.are.equal(2, #Terminaut.list())
    assert(Terminaut.focus("sh", { count = 13 }))
    assert.are.equal(shell_command_id, Terminaut.current())
    assert.are.equal(2, #Terminaut.list())
  end)

  it("passes empty strings as arguments in command lists", function()
    local id = assert(Terminaut.create({ "sh", "-c", 'test "$1" = ""', "_", "" }, { auto_close = false }))
    assert.is_true(vim.wait(3000, function()
      return Terminaut.list()[1].exited
    end))
    assert.are.equal(id, Terminaut.list()[1].id)
    assert.are.equal(0, Terminaut.list()[1].status)
  end)

  it("reuses an exited command with the same identity", function()
    ---@type terminaut.Command
    local cmd = { "sh", "-c", "exit 7" }
    assert(Terminaut.focus(cmd, { count = 6, auto_close = false }))
    local id = Terminaut.current()
    assert.is_true(vim.wait(3000, function()
      return Terminaut.list()[1].exited
    end))
    assert(Terminaut.focus(cmd, { count = 6 }))
    assert(Terminaut.focus(cmd, { count = 6 }))
    assert.are.equal(id, Terminaut.current())
    assert.are.equal(1, #Terminaut.list())
  end)

  it("loads terminal state without loading the UI", function()
    local child = MiniTest.new_child_neovim()
    child.start()
    local ok, err = pcall(function()
      child.lua("vim.opt.rtp:prepend(...)", { vim.fn.getcwd() })
      child.lua([[require("terminaut.terminals")]])
      assert.is_true(child.lua_get('package.loaded["terminaut.panel"] == nil'))
    end)
    child.stop()
    if not ok then
      error(err)
    end
  end)

  it("rejects Neovim versions below 0.11.0 before loading plugin modules", function()
    local child = MiniTest.new_child_neovim()
    child.start()
    local ok, err = pcall(function()
      child.lua("vim.opt.rtp:prepend(...)", { vim.fn.getcwd() })
      child.lua([[
        local version = vim.version
        local reported = { major = 0, minor = 10, patch = 9 }
        vim.version = setmetatable({ cmp = version.cmp }, {
          __call = function() return reported end,
        })
        local loaded, message = pcall(require, "terminaut")
        assert(not loaded and tostring(message):find("requires Neovim 0.11.0 or newer", 1, true))
        assert(package.loaded["terminaut.panel"] == nil)
        package.loaded["terminaut"] = nil
        reported = { major = 0, minor = 11, patch = 0 }
        loaded, message = pcall(require, "terminaut")
        assert(loaded, tostring(message))
      ]])
    end, debug.traceback)
    child.stop()
    if not ok then
      error(err)
    end
  end)
end)

describe("shell profiles", function()
  before_each(function()
    Support.cleanup()
    setup_test()
  end)
  it("validates shell configuration", function()
    local messages = {}
    for _, opts in ipairs({
      { shell = { default = { "zsh" } } },
      { shell = 42 },
      { profiles = { { name = "broken", cmd = {} } } },
      { profiles = "invalid" },
    }) do
      local ok, err = Terminaut.setup(opts)
      assert.is_nil(ok)
      messages[#messages + 1] = err
    end
    assert.are.equal(4, #messages)
    assert.is_truthy(messages[1]:find("command string or list of arguments", 1, true))
  end)

  it("always offers available built-in quick profiles", function()
    if vim.fn.has("win32") == 1 then
      MiniTest.skip("requires Unix profile detection")
    end
    local exepath, tmux = vim.fn.exepath, vim.env.TMUX
    local ok, err = xpcall(function()
      Terminaut.setup({})
      vim.env.TMUX = nil
      rawset(vim.fn, "exepath", function(name)
        local available = { bash = "/bin/bash", fish = "/usr/bin/fish", tmux = "/usr/bin/tmux" }
        return available[name] or ""
      end)
      ---@type terminaut.ShellProfile[]
      local profiles = shell_profiles()
      assert.are.equal(3, #profiles)
      assert.are.same({ "bash", "fish", "tmux" }, { profiles[1].name, profiles[2].name, profiles[3].name })
      assert.are.same({ "/bin/bash" }, profiles[1].cmd)
      assert.are.equal("", profiles[1].icon)
      assert.are.equal("", profiles[2].icon)
      assert.are.equal("", profiles[3].icon)
      assert.is_nil(profiles[4])
    end, debug.traceback)
    rawset(vim.fn, "exepath", exepath)
    vim.env.TMUX = tmux
    if not ok then
      error(err)
    end
  end)

  it("hides the detected tmux profile inside tmux but keeps explicit profiles", function()
    if vim.fn.has("win32") == 1 then
      MiniTest.skip("tmux profile detection is Unix-only")
    end
    local exepath, tmux = vim.fn.exepath, vim.env.TMUX
    local ok, err = xpcall(function()
      rawset(vim.fn, "exepath", function(name)
        return name == "tmux" and "/usr/bin/tmux" or ""
      end)
      Terminaut.setup({})

      vim.env.TMUX = "/tmp/tmux-123/default,1,0"
      local profiles = shell_profiles()
      assert.are.equal(0, #profiles)

      Terminaut.setup({ profiles = { { name = "tmux", cmd = { "tmux" } } } })
      profiles = shell_profiles()
      assert.are.equal(1, #profiles)
      assert.are.equal("tmux", profiles[1].name)
    end, debug.traceback)
    rawset(vim.fn, "exepath", exepath)
    vim.env.TMUX = tmux
    if not ok then
      error(err)
    end
  end)

  it("combines configured profiles with detected defaults", function()
    local exepath = vim.fn.exepath
    rawset(vim.fn, "exepath", function(name)
      return name == "bash" and "/bin/bash" or ""
    end)
    local ok, err = xpcall(function()
      Terminaut.setup({ profiles = { { name = "Custom", cmd = { "bash", "-l" } } } })
      local profiles = shell_profiles()
      assert.are.equal(2, #profiles)
      assert.are.equal("bash", profiles[1].name)
      assert.are.equal("Custom", profiles[2].name)
      assert.are.same({ "bash", "-l" }, profiles[2].cmd)
    end, debug.traceback)
    rawset(vim.fn, "exepath", exepath)
    if not ok then
      error(err)
    end
  end)
end)
