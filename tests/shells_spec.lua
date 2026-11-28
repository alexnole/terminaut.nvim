---@module "luassert"

local term = require("terminaut")

describe("shell profiles", function()
  it("validates shell configuration", function()
    assert.is_nil(term.setup({ shell = { detect = "yes" } }))
    assert.is_nil(term.setup({ shell = { profiles = { { name = "broken", cmd = {} } } } }))
    assert.is_nil(term.setup({ shell = { "sh" } }))
  end)

  it("offers only the platform's available built-in quick profiles", function()
    if vim.fn.has("win32") == 1 then
      require("mini.test").skip("requires Unix profile detection")
    end
    local exepath, tmux = vim.fn.exepath, vim.env.TMUX
    local ok, err = xpcall(function()
      assert(term.setup({ shell = { detect = true } }))
      vim.env.TMUX = nil
      vim.fn.exepath = function(name)
        local available = { bash = "/bin/bash", fish = "/usr/bin/fish", tmux = "/usr/bin/tmux" }
        return available[name] or ""
      end
      local profiles = require("terminaut.shells").list()
      assert.are.equal(3, #profiles)
      assert.are.same({ "bash", "fish", "tmux" }, { profiles[1].name, profiles[2].name, profiles[3].name })
      assert.are.same({ "/bin/bash" }, profiles[1].cmd)
      assert.is_nil(profiles[4])
    end, debug.traceback)
    vim.fn.exepath = exepath
    vim.env.TMUX = tmux
    if not ok then error(err) end
  end)

  it("hides the detected tmux profile inside tmux but keeps explicit profiles", function()
    if vim.fn.has("win32") == 1 then
      require("mini.test").skip("tmux profile detection is Unix-only")
    end
    local exepath, tmux = vim.fn.exepath, vim.env.TMUX
    local ok, err = xpcall(function()
      vim.fn.exepath = function(name) return name == "tmux" and "/usr/bin/tmux" or "" end
      assert(term.setup({ shell = { detect = true } }))

      vim.env.TMUX = "/tmp/tmux-123/default,1,0"
      local profiles = require("terminaut.shells").list()
      assert.are.equal(0, #profiles)

      assert(term.setup({ shell = {
        detect = true,
        profiles = { { name = "tmux", cmd = { "tmux" } } },
      } }))
      profiles = require("terminaut.shells").list()
      assert.are.equal(1, #profiles)
      assert.are.equal("tmux", profiles[1].name)
    end, debug.traceback)
    vim.fn.exepath = exepath
    vim.env.TMUX = tmux
    if not ok then error(err) end
  end)

  it("keeps configured profiles alongside detected defaults", function()
    local exepath = vim.fn.exepath
    vim.fn.exepath = function() return "" end
    local ok, err = xpcall(function()
      assert(term.setup({ shell = {
        profiles = { { name = "Custom", cmd = { "bash", "-l" } } },
      } }))
      local profiles = require("terminaut.shells").list()
      assert.are.equal(1, #profiles)
      assert.are.equal("Custom", profiles[1].name)
      assert.are.same({ "bash", "-l" }, profiles[1].cmd)
    end, debug.traceback)
    vim.fn.exepath = exepath
    if not ok then error(err) end
  end)
end)
