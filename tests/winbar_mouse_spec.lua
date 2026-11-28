---@module "luassert"

local function with_terminal(auto_insert, test)
  if vim.fn.has("win32") == 1 then
    require("mini.test").skip("requires a Unix PTY")
  end
  local socket = vim.fn.tempname()
  local root = vim.fn.getcwd()
  local command = ('vim.o.mouse = "a"; vim.opt.rtp:prepend(%q); ' ..
    '_G.test_editor = vim.api.nvim_get_current_win(); ' ..
    'assert(require("termorph").setup({ shell = { "sh" }, auto_insert = %s })); ' ..
    'assert(require("termorph").create())'):format(root, tostring(auto_insert))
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
    assert.is_true(vim.wait(3000, function()
      local ready, result = pcall(eval, '#require("termorph").list() == 1 and ' ..
        (auto_insert and 'vim.api.nvim_get_mode().mode == "t"' or 'vim.api.nvim_get_mode().mode ~= "t"'))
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
  for _, auto_insert in ipairs({ true, false }) do
    it("respects auto_insert=" .. tostring(auto_insert) .. " after mouse release", function()
      with_terminal(auto_insert, function(job, _, eval)
        local pos = eval("vim.fn.win_screenpos(vim.fn.win_getid())")
        local width = eval("vim.api.nvim_win_get_width(0)")
        local x, y = pos[2] + width - 2, pos[1]
        mouse(job, x, y, false)
        assert.is_true(vim.wait(3000, function()
          return eval('#require("termorph").list() == 2')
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
        return eval('#require("termorph").list() == 2 and vim.api.nvim_get_mode().mode == "t"')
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
        return eval('#require("termorph").list() == 2')
      end, 20))
      vim.rpcrequest(channel, "nvim_exec_lua", "vim.api.nvim_set_current_win(_G.test_editor)", {})
      mouse(job, x, y, true)
      vim.wait(100)
      assert.is_true(eval("vim.api.nvim_get_current_win() == _G.test_editor"))
      assert.are_not.equal("t", eval("vim.api.nvim_get_mode().mode"))
    end)
  end)
end)
