---@module "luassert"

local term = require("terminaut")
local helpers = require("helpers")

describe("terminal keymaps", function()
  after_each(helpers.cleanup)

  it("installs custom buffer-local mappings", function()
    local context
    assert(term.setup({
      shell = { default = { "sh" } },
      keys = {
        q = false,
        custom = { "<F7>", function(ctx) context = ctx end, mode = "n" },
      },
    }))
    local id = assert(term.create())
    local buf = term.list()[1].buf
    for _, mapping in ipairs(vim.api.nvim_buf_get_keymap(buf, "n")) do
      if mapping.lhs == "<F7>" then
        mapping.callback()
      end
      assert.are_not.equal("q", mapping.lhs)
    end
    assert.are.equal(id, context.id)
    assert.are.equal(buf, context.buf)
  end)

  it("handles real terminal input and navigation", function()
    local child = require("mini.test").new_child_neovim()
    child.start({ "--cmd", "set rtp^=" .. vim.fn.fnameescape(vim.fn.getcwd()) })
    local ok, err = pcall(function()
      child.lua([[
        local term = require("terminaut")
        assert(term.setup({
          shell = { default = { "sh" } },
          keys = {
            navigation = { "<C-l>", function()
              vim.schedule(function() vim.cmd.wincmd("l") end)
            end, mode = "t" },
          },
        }))
        assert(term.create())
        assert(term.create())
      ]])
      assert.is_true(child.lua_get([[vim.wait(1000, function() return vim.api.nvim_get_mode().mode == "t" end)]]))
      child.type_keys("<Esc>")
      assert.are.equal("t", child.lua_get("vim.api.nvim_get_mode().mode"))
      child.type_keys("<Esc>")
      assert.are_not.equal("t", child.lua_get("vim.api.nvim_get_mode().mode"))
      child.lua([[assert(require("terminaut").hide()); assert(require("terminaut").show())]])
      assert.is_true(child.lua_get([[vim.wait(1000, function() return vim.api.nvim_get_mode().mode == "t" end)]]))
      child.type_keys("<Esc>", "<Esc>")
      assert.are_not.equal("t", child.lua_get("vim.api.nvim_get_mode().mode"))
      local panel = child.api.nvim_get_current_win()
      child.type_keys("i")
      assert.is_true(child.lua_get([[vim.wait(1000, function() return vim.api.nvim_get_mode().mode == "t" end)]]))
      child.type_keys("<C-l>")
      assert.is_true(child.lua_get([[vim.wait(1000, function() return vim.bo.filetype == "terminaut" end)]]))
      assert.are_not.equal(panel, child.api.nvim_get_current_win())
      child.api.nvim_set_current_win(panel)
      assert.is_true(child.lua_get([[vim.wait(1000, function() return vim.api.nvim_get_mode().mode == "t" end)]]))
      child.type_keys("<Esc>", "<Esc>")
      child.lua([[assert(require("terminaut").setup({ auto_insert = false, shell = { default = { "sh" } } }))]])
      child.cmd("wincmd k")
      child.api.nvim_set_current_win(panel)
      assert.are_not.equal("t", child.lua_get("vim.api.nvim_get_mode().mode"))
    end)
    child.stop()
    if not ok then
      error(err)
    end
  end)

  it("enters terminal mode after the winbar creates a terminal", function()
    local child = require("mini.test").new_child_neovim()
    child.start({ "--cmd", "set rtp^=" .. vim.fn.fnameescape(vim.fn.getcwd()) })
    local ok, err = xpcall(function()
      child.lua([[
        vim.o.mouse = "a"
        assert(require("terminaut").setup({ shell = { default = { "sh" } }, auto_insert = true }))
        assert(require("terminaut").create())
      ]])
      assert.is_true(child.lua_get([[vim.wait(1000, function() return vim.api.nvim_get_mode().mode == "t" end)]]))
      child.lua([[vim.cmd.stopinsert(); require("terminaut.ui").new_terminal(0, 1, "l")]])
      local entered = vim.wait(1000, function()
        return child.lua_get([[#require("terminaut").list() == 2 and vim.api.nvim_get_mode().mode == "t"]])
      end, 10)
      if not entered then
        error(vim.inspect(child.lua_get([[{ count = #require("terminaut").list(), mode = vim.api.nvim_get_mode().mode }]])))
      end
    end, debug.traceback)
    child.stop()
    if not ok then
      error(err)
    end
  end)

  it("respects disabled auto-insert when creating from the winbar", function()
    local child = require("mini.test").new_child_neovim()
    child.start({ "--cmd", "set rtp^=" .. vim.fn.fnameescape(vim.fn.getcwd()) })
    local ok, err = pcall(function()
      child.lua([[
        assert(require("terminaut").setup({ shell = { default = { "sh" } }, auto_insert = false }))
        assert(require("terminaut").create())
        require("terminaut.ui").new_terminal(0, 1, "l")
      ]])
      assert.is_true(vim.wait(1000, function()
        return child.lua_get([[#require("terminaut").list() == 2]])
      end, 10))
      vim.wait(40)
      assert.are_not.equal("t", child.lua_get("vim.api.nvim_get_mode().mode"))
    end)
    child.stop()
    if not ok then
      error(err)
    end
  end)

  it("does not steal focus after creating from the winbar", function()
    local child = require("mini.test").new_child_neovim()
    child.start({ "--cmd", "set rtp^=" .. vim.fn.fnameescape(vim.fn.getcwd()) })
    local ok, err = pcall(function()
      child.lua([[
        assert(require("terminaut").setup({ shell = { default = { "sh" } }, auto_insert = true }))
        _G.editor = vim.api.nvim_get_current_win()
        assert(require("terminaut").create())
      ]])
      assert.is_true(child.lua_get([[vim.wait(1000, function() return vim.api.nvim_get_mode().mode == "t" end)]]))
      child.lua([[
        vim.cmd.stopinsert()
        require("terminaut.ui").new_terminal(0, 1, "l")
        vim.schedule(function() vim.api.nvim_set_current_win(_G.editor) end)
      ]])
      assert.is_true(vim.wait(1000, function()
        return child.lua_get([[#require("terminaut").list() == 2]])
      end, 10))
      vim.wait(40)
      assert.is_true(child.lua_get([[vim.api.nvim_get_current_win() == _G.editor]]))
      assert.are_not.equal("t", child.lua_get("vim.api.nvim_get_mode().mode"))
    end)
    child.stop()
    if not ok then
      error(err)
    end
  end)

  it("supports default and legacy mappings", function()
    assert(term.setup({ shell = { default = { "sh" } }, keys = { hide = { "x" }, custom = { "z", function() end, mode = "n" } } }))
    assert(term.create())
    local buf = term.list()[1].buf
    assert.is_truthy(helpers.mapping(buf, "n", "x"))
    assert.is_truthy(helpers.mapping(buf, "n", "z"))
    assert.is_nil(helpers.mapping(buf, "n", "q"))
    assert.is_nil(helpers.mapping(buf, "t", "<C-h>"))
    assert.is_nil(helpers.mapping(buf, "t", "<C-j>"))
    local escape = assert(helpers.mapping(buf, "t", "<Esc>"))
    assert.are.equal("<Esc>", escape())
    assert.are.equal("<C-\\><C-n>", escape())
    vim.wait(220)
    assert.are.equal("<Esc>", escape())
  end)

  it("hides the panel without stopping the shell", function()
    assert(term.setup({ shell = { default = { "sh" } } }))
    assert(term.create())
    local terminal = term.list()[1]
    assert(helpers.mapping(terminal.buf, "n", "q"))()
    assert.are.equal(-1, vim.fn.bufwinid(terminal.buf))
    assert.are.equal(-1, vim.fn.jobwait({ terminal.job }, 0)[1])
  end)

  it("opens the file under the terminal cursor", function()
    local child = require("mini.test").new_child_neovim()
    child.start({ "--cmd", "set rtp^=" .. vim.fn.fnameescape(vim.fn.getcwd()) })
    local ok, err = pcall(function()
      child.lua([[
        local term = require("terminaut")
        assert(term.setup({ shell = { default = { "sh", "-c", "printf tests/keys_spec.lua" } }, auto_insert = false }))
        _G.test_id = assert(term.create())
      ]])
      assert.is_true(child.lua_get([[vim.wait(3000, function() return require("terminaut").list()[1].exited end)]]))
      child.lua([[
        local term = require("terminaut")
        local buf = term.list()[1].buf
        vim.api.nvim_win_set_cursor(0, { 1, 0 })
        for _, map in ipairs(vim.api.nvim_buf_get_keymap(buf, "n")) do
          if map.lhs == "gf" then map.callback() end
        end
      ]])
      assert.is_true(child.lua_get([[vim.wait(1000, function() return vim.fn.expand("%:t") == "keys_spec.lua" end)]]))
      assert.is_true(child.lua_get([[vim.api.nvim_buf_is_valid(require("terminaut").list()[1].buf)]]))
    end)
    child.stop()
    if not ok then
      error(err)
    end
  end)
end)
