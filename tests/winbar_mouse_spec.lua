---@module "luassert"

local function with_terminal(auto_insert, test, first_override)
  if vim.fn.has("win32") == 1 then
    require("mini.test").skip("requires a Unix PTY")
  end
  local socket = vim.fn.tempname()
  local root = vim.fn.getcwd()
  local command = ('vim.o.mouse = "a"; vim.opt.rtp:prepend(%q); ' ..
    '_G.test_editor = vim.api.nvim_get_current_win(); ' ..
    'assert(require("terminaut").setup({ shell = { default = { "sh" } }, auto_insert = %s })); ' ..
    'assert(require("terminaut").create(nil, { auto_insert = %s }))')
    :format(root, tostring(auto_insert), tostring(first_override))
  local job = vim.fn.jobstart({
    vim.v.progpath, "--listen", socket, "-u", "NONE", "-c", "lua " .. command,
  }, { pty = true, width = 80, height = 24, env = { TERM = "xterm-256color" } })
  assert.is_true(job > 0)
  local channel
  local ok, err = xpcall(function()
    assert.is_true(vim.wait(5000, function()
      local connected, result = pcall(vim.fn.sockconnect, "pipe", socket, { rpc = true })
      if connected and result > 0 then
        channel = result
      end
      return channel ~= nil
    end, 20))
    local function eval(code)
      return vim.rpcrequest(channel, "nvim_exec_lua", "return " .. code, {})
    end
    local initial_auto = first_override
    if initial_auto == nil then
      initial_auto = auto_insert
    end
    assert.is_true(vim.wait(3000, function()
      local ready, result = pcall(eval, '#require("terminaut").list() == 1 and ' ..
        (initial_auto and 'vim.api.nvim_get_mode().mode == "t"' or 'vim.api.nvim_get_mode().mode ~= "t"'))
      return ready and result
    end, 20))
    test(job, channel, eval)
  end, debug.traceback)
  if channel then
    pcall(vim.fn.chanclose, channel)
  end
  pcall(vim.fn.jobstop, job)
  vim.fn.jobwait({ job }, 1000)
  pcall(vim.fn.delete, socket)
  if not ok then
    error(err)
  end
end

local function mouse(job, x, y, release)
  local suffix = release and "m" or "M"
  vim.fn.chansend(job, ("\27[<0;%d;%d%s"):format(x, y, suffix))
end

describe("terminal winbar mouse", function()
  it("opens the shell picker on a right click", function()
    with_terminal(true, function(job, channel, eval)
      vim.rpcrequest(channel, "nvim_exec_lua", [[
        require("terminaut").setup({ shell = {
          detect = false, profiles = { { name = "Test shell", cmd = { "sh" } } },
        } })
        vim.ui.select = function(items, _, callback)
          _G.shell_choices = items
          _G.choose_shell = callback
        end
      ]], {})
      local pos = eval("vim.fn.win_screenpos(vim.fn.win_getid())")
      local width = eval("vim.api.nvim_win_get_width(0)")
      local x, y = pos[2] + width - 2, pos[1]
      vim.fn.chansend(job, ("\27[<2;%d;%dM\27[<2;%d;%dm"):format(x, y, x, y))
      assert.is_true(vim.wait(3000, function() return eval("_G.shell_choices ~= nil") end, 20))
      assert.are.equal("Test shell", eval("_G.shell_choices[1].name"))
      assert.are.equal(1, eval('#require("terminaut").list()'))
      vim.rpcrequest(channel, "nvim_exec_lua", "_G.choose_shell(nil)", {})
      assert.are.equal(1, eval('#require("terminaut").list()'))
      vim.rpcrequest(channel, "nvim_exec_lua", "_G.choose_shell(_G.shell_choices[1])", {})
      assert.is_true(vim.wait(3000, function() return eval('#require("terminaut").list() == 2') end, 20))
      assert.are.equal("Test shell", eval('require("terminaut").list()[2].name'))
    end)
  end)

  for _, auto_insert in ipairs({ true, false }) do
    it("respects auto_insert=" .. tostring(auto_insert) .. " after mouse release", function()
      with_terminal(auto_insert, function(job, _, eval)
        local pos = eval("vim.fn.win_screenpos(vim.fn.win_getid())")
        local width = eval("vim.api.nvim_win_get_width(0)")
        local x, y = pos[2] + width - 2, pos[1]
        mouse(job, x, y, false)
        assert.is_true(vim.wait(3000, function()
          return eval('#require("terminaut").list() == 2')
        end, 20))
        -- Let creation and deferred mode changes finish before releasing.
        vim.wait(100)
        mouse(job, x, y, true)
        vim.wait(100)
        assert.is_true(vim.wait(3000, function()
          return eval(auto_insert and 'vim.api.nvim_get_mode().mode == "t"'
            or 'vim.api.nvim_get_mode().mode ~= "t"')
        end, 20))
      end)
    end)
  end

  it("enters terminal mode on a quick click", function()
    with_terminal(true, function(job, _, eval)
      local pos = eval("vim.fn.win_screenpos(vim.fn.win_getid())")
      local width = eval("vim.api.nvim_win_get_width(0)")
      local x, y = pos[2] + width - 2, pos[1]
      mouse(job, x, y, false)
      mouse(job, x, y, true)
      assert.is_true(vim.wait(3000, function()
        return eval('#require("terminaut").list() == 2 and vim.api.nvim_get_mode().mode == "t"')
      end, 20))
    end)
  end)

  it("does not steal focus if the user leaves before release", function()
    with_terminal(true, function(job, channel, eval)
      local pos = eval("vim.fn.win_screenpos(vim.fn.win_getid())")
      local width = eval("vim.api.nvim_win_get_width(0)")
      local x, y = pos[2] + width - 2, pos[1]
      mouse(job, x, y, false)
      assert.is_true(vim.wait(3000, function()
        return eval('#require("terminaut").list() == 2')
      end, 20))
      vim.rpcrequest(channel, "nvim_exec_lua", "vim.api.nvim_set_current_win(_G.test_editor)", {})
      mouse(job, x, y, true)
      vim.wait(100)
      assert.is_true(eval("vim.api.nvim_get_current_win() == _G.test_editor"))
      assert.are_not.equal("t", eval("vim.api.nvim_get_mode().mode"))
    end)
  end)

end)

describe("terminal sidebar mouse", function()
  it("focuses and highlights a row on the first click from the terminal", function()
    with_terminal(true, function(job, channel, eval)
      vim.rpcrequest(channel, "nvim_exec_lua", 'assert(require("terminaut").create())', {})
      local selected = eval('require("terminaut").current()')
      local sidebar = eval([[(function()
        for _, win in ipairs(vim.api.nvim_list_wins()) do
          if vim.bo[vim.api.nvim_win_get_buf(win)].filetype == "terminaut" then return win end
        end
      end)()]])
      local pos = eval(("vim.fn.win_screenpos(%d)"):format(sidebar))
      local x, y = pos[2] + 1, pos[1] + 1
      mouse(job, x, y, false)
      mouse(job, x, y, true)
      assert.is_true(vim.wait(3000, function()
        return eval(("vim.api.nvim_get_current_win() == %d"):format(sidebar))
      end, 20))
      assert.are.equal(1, eval(("vim.api.nvim_win_get_cursor(%d)[1]"):format(sidebar)))
      assert.is_true(eval(("vim.wo[%d].cursorline"):format(sidebar)))
      assert.are.equal(selected, eval('require("terminaut").current()'))
    end)
  end)

  local cases = {
    { global = true, expected = true },
    { global = false, expected = false },
    { global = true, override = false, expected = false },
    { global = false, override = true, expected = true },
  }
  for _, case in ipairs(cases) do
    it(("respects global=%s and override=%s after selection"):format(tostring(case.global), tostring(case.override)), function()
      with_terminal(case.global, function(job, channel, eval)
        local first = eval('require("terminaut").current()')
        vim.rpcrequest(channel, "nvim_exec_lua", 'assert(require("terminaut").create())', {})
        local sidebar = eval([[(function()
          for _, win in ipairs(vim.api.nvim_list_wins()) do
            if vim.bo[vim.api.nvim_win_get_buf(win)].filetype == "terminaut" then return win end
          end
        end)()]])
        assert.is_truthy(sidebar)
        vim.rpcrequest(channel, "nvim_set_current_win", sidebar)
        local pos = eval(("vim.fn.win_screenpos(%d)"):format(sidebar))
        local x, y = pos[2] + 1, pos[1] + 1
        local previous = eval('require("terminaut").current()')
        mouse(job, x, y, false)
        mouse(job, x, y, true)
        vim.wait(50)
        assert.are.equal(previous, eval('require("terminaut").current()'))
        assert.are.equal(1, eval(("vim.api.nvim_win_get_cursor(%d)[1]"):format(sidebar)))
        assert.are.equal(sidebar, eval("vim.api.nvim_get_current_win()"))
        mouse(job, x, y, false)
        assert.is_true(vim.wait(3000, function()
          return eval('require("terminaut").current()') == first
        end, 20))
        vim.wait(100)
        mouse(job, x, y, true)
        vim.wait(100)
        assert.is_true(vim.wait(3000, function()
          return eval(case.expected and 'vim.api.nvim_get_mode().mode == "t"'
            or 'vim.api.nvim_get_mode().mode ~= "t"')
        end, 20))
        assert.is_true(eval('vim.api.nvim_get_current_buf() == require("terminaut").list()[1].buf'))
      end, case.override)
    end)
  end

  it("does not enter terminal mode for an exited terminal", function()
    with_terminal(true, function(job, channel, eval)
      local first = eval('require("terminaut").current()')
      eval('vim.fn.jobstop(require("terminaut").list()[1].job)')
      assert.is_true(vim.wait(3000, function()
        return eval('require("terminaut").list()[1].exited')
      end, 20))
      vim.rpcrequest(channel, "nvim_exec_lua", 'assert(require("terminaut").create())', {})
      local sidebar = eval([[(function()
        for _, win in ipairs(vim.api.nvim_list_wins()) do
          if vim.bo[vim.api.nvim_win_get_buf(win)].filetype == "terminaut" then return win end
        end
      end)()]])
      vim.rpcrequest(channel, "nvim_set_current_win", sidebar)
      local pos = eval(("vim.fn.win_screenpos(%d)"):format(sidebar))
      local x, y = pos[2] + 1, pos[1] + 1
      mouse(job, x, y, false)
      mouse(job, x, y, true)
      vim.wait(50)
      mouse(job, x, y, false)
      assert.is_true(vim.wait(3000, function()
        return eval('require("terminaut").current()') == first
      end, 20))
      mouse(job, x, y, true)
      vim.wait(100)
      assert.are_not.equal("t", eval("vim.api.nvim_get_mode().mode"))
    end)
  end)

  it("does not steal focus if the user leaves before release", function()
    with_terminal(true, function(job, channel, eval)
      vim.rpcrequest(channel, "nvim_exec_lua", 'assert(require("terminaut").create())', {})
      local first = eval('require("terminaut").list()[1].id')
      local sidebar = eval([[(function()
        for _, win in ipairs(vim.api.nvim_list_wins()) do
          if vim.bo[vim.api.nvim_win_get_buf(win)].filetype == "terminaut" then return win end
        end
      end)()]])
      vim.rpcrequest(channel, "nvim_set_current_win", sidebar)
      local pos = eval(("vim.fn.win_screenpos(%d)"):format(sidebar))
      local x, y = pos[2] + 1, pos[1] + 1
      mouse(job, x, y, false)
      mouse(job, x, y, true)
      vim.wait(50)
      mouse(job, x, y, false)
      assert.is_true(vim.wait(3000, function()
        return eval('require("terminaut").current()') == first
      end, 20))
      vim.rpcrequest(channel, "nvim_exec_lua", "vim.api.nvim_set_current_win(_G.test_editor)", {})
      mouse(job, x, y, true)
      vim.wait(100)
      assert.is_true(eval("vim.api.nvim_get_current_win() == _G.test_editor"))
      assert.are_not.equal("t", eval("vim.api.nvim_get_mode().mode"))
    end)
  end)
end)

describe("terminal sidebar winbar", function()
  for _, offset in ipairs({ 1, 20 }) do
    it("focuses the sidebar without changing selection at column " .. offset, function()
      with_terminal(true, function(job, channel, eval)
        vim.rpcrequest(channel, "nvim_exec_lua", 'assert(require("terminaut").create())', {})
        assert.is_true(vim.wait(3000, function()
          return eval('vim.api.nvim_get_mode().mode == "t" and #require("terminaut").list() == 2')
        end, 20))
        local selected = eval('require("terminaut").current()')
        local terminal_buf = eval("vim.api.nvim_get_current_buf()")
        local sidebar = eval([[(function()
          for _, win in ipairs(vim.api.nvim_list_wins()) do
            if vim.bo[vim.api.nvim_win_get_buf(win)].filetype == "terminaut" then return win end
          end
        end)()]])
        local pos = eval(("vim.fn.win_screenpos(%d)"):format(sidebar))
        local x, y = pos[2] + offset, pos[1]
        mouse(job, x, y, false)
        vim.wait(100)
        mouse(job, x, y, true)
        assert.is_true(vim.wait(3000, function()
          return eval(("vim.api.nvim_get_current_win() == %d"):format(sidebar))
            and eval('vim.api.nvim_get_mode().mode == "n"')
        end, 20))
        assert.are.equal(selected, eval('require("terminaut").current()'))
        assert.is_true(eval(("vim.api.nvim_buf_is_valid(%d)"):format(terminal_buf)))
        assert.are.equal(-1, eval('vim.fn.jobwait({ require("terminaut").list()[2].job }, 0)[1]'))
      end)
    end)
  end
end)

describe("terminal sidebar focus", function()
  for _, target_name in ipairs({ "editor", "terminal" }) do
    it("lets a click focus the " .. target_name .. " after returning to Neovim", function()
      with_terminal(true, function(job, channel, eval)
        vim.rpcrequest(channel, "nvim_exec_lua", 'assert(require("terminaut").create())', {})
        local panel = eval("vim.api.nvim_get_current_win()")
        local editor = eval("_G.test_editor")
        vim.rpcrequest(channel, "nvim_exec_lua", [[
          vim.api.nvim_buf_set_lines(vim.api.nvim_win_get_buf(_G.test_editor), 0, -1, false,
            { "first line", "second line", "third line", "fourth line" })
        ]], {})
        local sidebar = eval([[(function()
          for _, win in ipairs(vim.api.nvim_list_wins()) do
            if vim.bo[vim.api.nvim_win_get_buf(win)].filetype == "terminaut" then return win end
          end
        end)()]])
        vim.rpcrequest(channel, "nvim_set_current_win", sidebar)
        vim.fn.chansend(job, "\27[O\27[I")
        local target = target_name == "editor" and editor or panel
        local pos = eval(("vim.fn.win_screenpos(%d)"):format(target))
        local x, y = pos[2] + 8, pos[1] + 2
        mouse(job, x, y, false)
        mouse(job, x, y, true)
        vim.wait(100)
        assert.is_true(vim.wait(3000, function()
          return eval(("vim.api.nvim_get_current_win() == %d"):format(target))
        end, 20))
        if target_name == "editor" then
          assert.are.equal(3, eval("vim.api.nvim_win_get_cursor(0)[1]"))
        else
          assert.is_true(vim.wait(3000, function()
            return eval('vim.api.nvim_get_mode().mode == "t"')
          end, 20))
        end
      end)
    end)
  end
end)
