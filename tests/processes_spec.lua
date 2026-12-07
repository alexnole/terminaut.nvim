---@module 'luassert'

local Processes = require("terminaut.processes")

describe("processes", function()
  it("identifies the current operating system", function()
    local system = vim.uv.os_uname().sysname
    assert.are.equal(system == "Windows_NT", Processes.is_windows())
    assert.are.equal(system == "Darwin", Processes.is_mac())
  end)

  it("reports no child process for a missing terminal", function()
    local result
    Processes.has_child_process(nil, function(has_child_process)
      result = has_child_process
    end)
    assert.is_false(result)
  end)

  it("parses macOS process listings into foreground process names", function()
    local output = table.concat({
      "  101  202 zsh",
      "  202  202 vim",
      "  303  303 sleep",
      "  404   -1 launchd",
    }, "\n")
    assert.same({ [101] = "vim", [303] = "sleep" }, Processes.parse_macos_processes(output, { 101, 303, 404 }))
  end)

  it("chooses a heuristic leaf from Windows process trees", function()
    local output = table.concat({
      "101|1|powershell.exe",
      "102|101|conhost.exe",
      "103|101|node.exe",
      "104|103|claude.exe",
      "201|1|cmd.exe",
      "202|201|cmd.exe",
      "301|1|python.exe",
    }, "\n")
    assert.same({
      [101] = "node.exe",
      [201] = "cmd.exe",
      [301] = "python.exe",
    }, Processes.parse_windows_processes(output, { 101, 201, 301 }))
  end)
end)
