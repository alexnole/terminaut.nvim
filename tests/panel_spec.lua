---@module 'luassert'

local Terminals = require("terminaut.terminals")
local MiniTest = package.loaded["mini.test"]
local Panel = require("terminaut.panel")
local Support = require("support")
local Terminaut = require("terminaut")

local function has_child_process(id)
  local complete, result = false, nil
  Terminals.get(id):has_child_process(function(value)
    complete, result = true, value
  end)
  assert.is_true(vim.wait(1500, function()
    return complete
  end, 20))
  return result
end

local function with_terminal(auto_insert, test, first_override, start_insert, first_start_override)
  if vim.fn.has("win32") == 1 then
    MiniTest.skip("requires a Unix PTY")
  end
  local socket = vim.fn.tempname()
  local root = vim.fn.getcwd()
  local command = (
    'vim.o.mouse = "a"; vim.opt.rtp:prepend(%q); '
    .. "_G.test_editor = vim.api.nvim_get_current_win(); "
    .. 'require("terminaut").setup({ shell = { "sh" }, start_insert = %s, auto_insert = %s, auto_close = false }); '
    .. 'assert(require("terminaut").create(nil, { auto_insert = %s, start_insert = %s }))'
  ):format(
    root,
    tostring(start_insert ~= false),
    tostring(auto_insert),
    tostring(first_override),
    tostring(first_start_override)
  )
  local job = vim.fn.jobstart({
    vim.v.progpath,
    "--listen",
    socket,
    "-u",
    "NONE",
    "-c",
    "lua " .. command,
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
    local initial_insert = first_start_override
    if initial_insert == nil then
      initial_insert = start_insert ~= false
    end
    assert.is_true(vim.wait(3000, function()
      local ready, result = pcall(
        eval,
        '#require("terminaut").list() == 1 and '
          .. (initial_insert and 'vim.api.nvim_get_mode().mode == "t"' or 'vim.api.nvim_get_mode().mode ~= "t"')
      )
      return ready and result == true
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

local editor, getmousepos
local original_getmousepos = vim.fn.getmousepos

describe("terminal panel", function()
  before_each(function()
    Support.cleanup()
    rawset(vim.fn, "getmousepos", original_getmousepos)
    editor = vim.api.nvim_get_current_win()
    getmousepos = vim.fn.getmousepos
    Terminaut.setup({ shell = { "sh" }, auto_insert = false })
  end)
  it("shows a themed winbar only for a single terminal", function()
    local id = assert(Terminaut.create(nil, { name = "shell", icon = "" }))
    local panel = vim.api.nvim_get_current_win()
    local winbar = vim.api.nvim_eval_statusline(vim.wo[panel].winbar, {
      winid = panel,
      use_winbar = true,
      highlights = true,
    })
    assert.is_truthy(winbar.str:find(" shell  ", 1, true))
    local title = false
    for _, highlight in ipairs(winbar.highlights) do
      title = title or highlight.group == "Title"
    end
    assert.is_true(title)
    assert.is_nil(Support.sidebar())
    assert(Terminaut.rename(id, "100% shell"))
    winbar = vim.api.nvim_eval_statusline(vim.wo[panel].winbar, { winid = panel, use_winbar = true })
    assert.is_truthy(winbar.str:find("100% shell", 1, true))
    assert(Terminaut.create())
    local sidebar = assert(Support.sidebar())
    local sidebar_title = vim.api.nvim_eval_statusline(vim.wo[sidebar].winbar, {
      winid = sidebar,
      use_winbar = true,
      highlights = true,
    })
    assert.is_truthy(sidebar_title.str:find("Terminals", 1, true))
    assert.are.equal("Title", sidebar_title.highlights[1].group)
    assert.are.equal(2, vim.api.nvim_buf_line_count(vim.api.nvim_win_get_buf(sidebar)))
    for _, line in ipairs(vim.api.nvim_buf_get_lines(vim.api.nvim_win_get_buf(sidebar), 0, -1, false)) do
      assert.is_nil(line:find("▸", 1, true))
    end
    local sidebar_lines = vim.api.nvim_buf_get_lines(vim.api.nvim_win_get_buf(sidebar), 0, -1, false)
    assert.is_truthy(sidebar_lines[1]:find("  ", 1, true))
    assert.is_truthy(sidebar_lines[2]:find("  ", 1, true))
    assert.are.equal("", vim.wo[panel].winbar)
    local current = assert(Terminaut.current())
    assert(Terminaut.close(current))
    assert.is_nil(Support.sidebar())
    winbar = vim.api.nvim_eval_statusline(vim.wo[panel].winbar, { winid = panel, use_winbar = true })
    assert.is_truthy(winbar.str:find(" 100% shell  ", 1, true))
  end)
  it("shows multiple terminals in a floating panel with the sidebar on the left", function()
    Terminaut.setup({
      shell = { "sh" },
      auto_insert = false,
      layout = "float",
      float = { width = 0.6, height = 0.5, border = "double" },
      sidebar = { position = "left" },
    })
    assert(Terminaut.create())
    local panel = vim.api.nvim_get_current_win()
    assert.are.equal("editor", vim.api.nvim_win_get_config(panel).relative)
    assert.is_nil(Support.sidebar())
    assert(Terminaut.create())
    local sidebar = assert(Support.sidebar())
    local panel_config = vim.api.nvim_win_get_config(panel)
    local sidebar_config = vim.api.nvim_win_get_config(sidebar)
    assert.are.equal("editor", panel_config.relative)
    assert.are.equal("editor", sidebar_config.relative)
    assert.are.equal(panel_config.zindex, sidebar_config.zindex)
    assert.are.equal("╦", panel_config.border[1])
    assert.are.equal("╩", panel_config.border[7])
    assert.are.same({ "║", "FloatBorder" }, panel_config.border[8])
    assert.are.equal("═", sidebar_config.border[2])
    assert.are.equal("╦", sidebar_config.border[3])
    assert.are.equal("╩", sidebar_config.border[5])
    assert.are.equal(math.floor((vim.o.columns - 4) * 0.6) - 1, panel_config.width + sidebar_config.width)
    assert.are.equal(math.floor((vim.o.lines - vim.o.cmdheight - 4) * 0.5), panel_config.height)
    assert.are.equal(sidebar_config.col + sidebar_config.width + 1, panel_config.col)
    assert.are.equal("FloatBorder", sidebar_config.border[4][2])
    assert(Terminaut.hide())
  end)
  it("positions a floating sidebar on the right and navigates toward it", function()
    Terminaut.setup({
      shell = { "sh" },
      auto_insert = false,
      layout = "float",
      float = { border = "double" },
      sidebar = { position = "right" },
      keys = {
        nav_h = { "<C-h>", "nav_h", mode = { "n", "t" }, expr = true },
        nav_l = { "<C-l>", "nav_l", mode = { "n", "t" }, expr = true },
      },
    })
    assert(Terminaut.create())
    assert(Terminaut.create())
    local panel = vim.api.nvim_get_current_win()
    local sidebar = assert(Support.sidebar())
    local panel_config = vim.api.nvim_win_get_config(panel)
    local sidebar_config = vim.api.nvim_win_get_config(sidebar)
    assert.is_true(panel_config.col < sidebar_config.col)
    assert.are.equal(sidebar_config.col, panel_config.col + panel_config.width + 1)
    assert.are.equal(panel_config.zindex, sidebar_config.zindex)
    assert.are.equal("╦", panel_config.border[3])
    assert.are.equal("╩", panel_config.border[5])
    assert.are.equal("╦", sidebar_config.border[1])
    assert.are.equal("╩", sidebar_config.border[7])
    assert.are.same({ "║", "FloatBorder" }, sidebar_config.border[8])
    assert.is_true(require("terminaut.panel").navigate("l"))
    assert.are.equal(sidebar, vim.api.nvim_get_current_win())
    assert.is_true(require("terminaut.panel").navigate("h"))
    assert.are.equal(panel, vim.api.nvim_get_current_win())
  end)

  it("changes sidebar position while the panel is visible", function()
    Terminaut.setup({ shell = { "sh" }, auto_insert = false, layout = "float" })
    assert(Terminaut.create())
    assert(Terminaut.create())
    local panel = require("terminaut.panel")
    assert.is_true(Terminaut.set_sidebar_position("left"))
    assert.are.equal("left", require("terminaut.config").opts.sidebar.position)
    local sidebar = assert(Support.sidebar())
    assert.is_true(
      vim.api.nvim_win_get_config(sidebar).col < vim.api.nvim_win_get_config(vim.api.nvim_get_current_win()).col
    )
    assert.is_true(Terminaut.cycle_sidebar_position())
    assert.are.equal("right", require("terminaut.config").opts.sidebar.position)
    assert.is_nil(Terminaut.set_sidebar_position("top"))
    assert.is_true(panel.is_visible())
  end)

  it("hides the panel when q is pressed in the sidebar", function()
    Terminaut.setup({ shell = { "sh" }, auto_insert = false })
    assert(Terminaut.create())
    assert(Terminaut.create())
    local sidebar = assert(Support.sidebar())
    vim.api.nvim_set_current_win(sidebar)
    vim.api.nvim_feedkeys("q", "x", false)
    assert.is_true(vim.wait(1000, function()
      return not require("terminaut.panel").is_visible()
    end))
  end)

  it("uses the configured shell's icon or the generic icon", function()
    if vim.fn.has("win32") == 1 or vim.fn.exepath("bash") == "" then
      MiniTest.skip("requires a Unix bash executable")
    end
    Terminaut.setup({ shell = { "bash" }, auto_insert = false })
    assert(Terminaut.create())
    assert.are.equal("", Terminaut.list()[1].icon)
    local panel = vim.api.nvim_get_current_win()
    local winbar = vim.api.nvim_eval_statusline(vim.wo[panel].winbar, { winid = panel, use_winbar = true })
    assert.is_truthy(winbar.str:find(" bash", 1, true))

    Support.cleanup()
    Terminaut.setup({ shell = { "sh" }, auto_insert = false })
    assert(Terminaut.create())
    assert.is_nil(Terminaut.list()[1].icon)
    panel = vim.api.nvim_get_current_win()
    winbar = vim.api.nvim_eval_statusline(vim.wo[panel].winbar, { winid = panel, use_winbar = true })
    assert.is_truthy(winbar.str:find(" sh", 1, true))
  end)

  it("tracks a Unix foreground process and restores the shell name", function()
    if vim.fn.has("linux") ~= 1 and vim.fn.has("mac") ~= 1 then
      MiniTest.skip("foreground process tracking requires Linux or macOS")
    end
    Terminaut.setup({ shell = { "sh" }, auto_close = false, auto_insert = false })
    local id = assert(Terminaut.create())
    local terminal = assert(Terminals.get(id))
    local channel = vim.bo[terminal.buf].channel
    assert.are.equal("sh", terminal.name)

    assert.is_true(vim.fn.chansend(channel, "sleep 0.5\n") > 0)
    assert.is_true(vim.wait(2000, function()
      return Terminals.get(id).name == "sleep"
    end, 20))
    assert.is_true(vim.wait(2000, function()
      return Terminals.get(id).name == "sh"
    end, 20))

    assert.is_true(vim.fn.chansend(channel, "sleep 0.5 &\n") > 0)
    vim.wait(50)
    assert.is_true(has_child_process(id))
    assert.are.equal("sh", Terminals.get(id).name)

    assert(Terminaut.close(id))
    local fixed_id = assert(Terminaut.create(nil, { name = "Fixed" }))
    local fixed = assert(Terminals.get(fixed_id))
    assert.is_true(vim.fn.chansend(vim.bo[fixed.buf].channel, "sleep 0.5\n") > 0)
    vim.wait(50)
    assert.is_true(has_child_process(fixed_id))
    assert.are.equal("Fixed", Terminals.get(fixed_id).name)
  end)

  it("creates a terminal from the winbar callback", function()
    assert(Terminaut.create())
    Panel.new_terminal(0, 1, "l")
    assert.is_true(vim.wait(1000, function()
      return #Terminaut.list() == 2
    end))
    assert.is_truthy(Support.sidebar())
  end)

  it("creates a default terminal with a from the sidebar", function()
    assert(Terminaut.create())
    assert(Terminaut.create())
    local sidebar = assert(Support.sidebar())
    assert(Support.mapping(vim.api.nvim_win_get_buf(sidebar), "n", "a"))()
    assert.is_true(vim.wait(1000, function()
      return #Terminaut.list() == 3
    end))
    assert.are.equal("sh", Terminaut.list()[3].name)
  end)

  it("opens the shell picker with A from the sidebar", function()
    local exepath = vim.fn.exepath
    rawset(vim.fn, "exepath", function()
      return ""
    end)
    Terminaut.setup({
      shell = { "sh" },
      profiles = {
        { name = "Picked shell", cmd = { "sh" } },
      },
    })
    assert(Terminaut.create())
    assert(Terminaut.create())
    local selected
    local select = vim.ui.select
    rawset(vim.ui, "select", function(items, opts, callback)
      selected = { items = items, prompt = opts.prompt }
      callback(items[1])
    end)
    local sidebar = assert(Support.sidebar())
    assert(Support.mapping(vim.api.nvim_win_get_buf(sidebar), "n", "A"))()
    assert.is_true(vim.wait(1000, function()
      return #Terminaut.list() == 3
    end))
    rawset(vim.ui, "select", select)
    assert.are.equal("Select shell", selected.prompt)
    assert.are.equal("Picked shell", Terminaut.list()[3].name)
    rawset(vim.fn, "exepath", exepath)
  end)

  it("renames and deletes the terminal under the sidebar cursor", function()
    local first = assert(Terminaut.create())
    local second = assert(Terminaut.create())
    local sidebar = assert(Support.sidebar())
    local buf = vim.api.nvim_win_get_buf(sidebar)
    vim.api.nvim_win_set_cursor(sidebar, { 1, 0 })

    local input = vim.ui.input
    rawset(vim.ui, "input", function(opts, callback)
      assert.are.equal("sh", opts.default)
      callback("renamed")
    end)
    assert(Support.mapping(buf, "n", "r"))()
    rawset(vim.ui, "input", input)
    assert.are.equal("renamed", Terminaut.list()[1].name)

    vim.api.nvim_win_set_cursor(sidebar, { 1, 0 })
    assert(Support.mapping(buf, "n", "d"))()
    assert.are.equal(1, #Terminaut.list())
    assert.are.equal(second, Terminaut.list()[1].id)
    assert.is_nil(Terminals.get(first))
  end)

  it("asks before deleting a terminal with a running child process", function()
    local first = assert(Terminaut.create())
    assert(Terminaut.create())
    local Processes = require("terminaut.processes")
    local original_check = Processes.has_child_process
    local select = vim.ui.select
    rawset(Processes, "has_child_process", function(terminal, callback)
      callback(terminal.id == first)
    end)
    local choice
    rawset(vim.ui, "select", function(items, opts, callback)
      choice = { items = items, prompt = opts.prompt }
      callback("No")
    end)
    local sidebar = assert(Support.sidebar())
    local buf = vim.api.nvim_win_get_buf(sidebar)
    vim.api.nvim_win_set_cursor(sidebar, { 1, 0 })
    assert(Support.mapping(buf, "n", "d"))()
    assert.are.equal(first, Terminaut.list()[1].id)
    assert.are.equal("Yes", choice.items[1])
    assert.are.equal("No", choice.items[2])
    assert.is_truthy(choice.prompt:find("process is still running", 1, true))

    rawset(vim.ui, "select", function(_, _, callback)
      callback("Yes")
    end)
    assert(Support.mapping(buf, "n", "d"))()
    rawset(Processes, "has_child_process", original_check)
    rawset(vim.ui, "select", select)
    assert.are.equal(1, #Terminaut.list())
    assert.are_not.equal(first, Terminaut.list()[1].id)
  end)

  it("preserves editor options while removing terminal gutters", function()
    vim.wo.number, vim.wo.relativenumber, vim.wo.list = true, true, true
    assert(Terminaut.create())
    assert.is_false(vim.wo.number)
    assert.is_false(vim.wo.relativenumber)
    assert.is_false(vim.wo.list)
    assert.are.equal("no", vim.wo.signcolumn)
    assert.are.equal("0", vim.wo.foldcolumn)
    assert.are.equal("", vim.wo.statuscolumn)
    assert.is_true(vim.wo[editor].number)
    assert.is_true(vim.wo[editor].relativenumber)
    assert.is_true(vim.wo[editor].list)
  end)

  it("uses a full-width themed sidebar cursor line when CursorLine is transparent", function()
    local names = { "CursorLine", "PmenuSel", "TerminautCursorLine" }
    local saved = {}
    for _, name in ipairs(names) do
      saved[name] = vim.api.nvim_get_hl(0, { name = name, link = true })
    end
    local ok, err = xpcall(function()
      vim.api.nvim_set_hl(0, "CursorLine", {})
      vim.api.nvim_set_hl(0, "PmenuSel", { bg = 0x334455 })
      vim.api.nvim_set_hl(0, "TerminautCursorLine", {})
      assert(Terminaut.create())
      assert(Terminaut.create())
      local sidebar = assert(Support.sidebar())
      assert.is_true(vim.wo[sidebar].cursorline)
      assert.are.equal("line", vim.wo[sidebar].cursorlineopt)
      assert.are.equal("CursorLine:TerminautCursorLine", vim.wo[sidebar].winhighlight)
      assert.are.equal(0x334455, vim.api.nvim_get_hl(0, { name = "TerminautCursorLine", link = false }).bg)
      vim.api.nvim_set_hl(0, "CursorLine", { bg = 0x556677 })
      vim.api.nvim_exec_autocmds("ColorScheme", {})
      assert.are.equal(0x556677, vim.api.nvim_get_hl(0, { name = "TerminautCursorLine", link = false }).bg)
    end, debug.traceback)
    for _, name in ipairs(names) do
      vim.api.nvim_set_hl(0, name, saved[name])
    end
    if not ok then
      error(err)
    end
  end)

  it("selects terminals with sidebar keyboard and mouse callbacks", function()
    local first = assert(Terminaut.create())
    local second = assert(Terminaut.create())
    local sidebar = assert(Support.sidebar())
    local buf = vim.api.nvim_win_get_buf(sidebar)
    vim.api.nvim_win_set_cursor(sidebar, { 1, 0 })
    assert(Support.mapping(buf, "n", "<CR>"))()
    assert.are.equal(first, Terminaut.current())
    rawset(vim.fn, "getmousepos", function()
      return { winid = sidebar, line = 2 }
    end)
    assert(Support.mapping(buf, "n", "<LeftMouse>"))()
    assert.are.equal(first, Terminaut.current())
    assert.are.equal(2, vim.api.nvim_win_get_cursor(sidebar)[1])
    assert(Support.mapping(buf, "n", "<2-LeftMouse>"))()
    rawset(vim.fn, "getmousepos", getmousepos)
    assert.are.equal(second, Terminaut.current())
  end)

  it("hides the panel when the sidebar is closed externally", function()
    assert(Terminaut.create())
    assert(Terminaut.create())
    local panel = vim.api.nvim_get_current_win()
    vim.api.nvim_win_close(assert(Support.sidebar()), true)
    assert.is_true(vim.wait(1000, function()
      return not vim.api.nvim_win_is_valid(panel)
    end))
    assert(Terminaut.show())
    assert.is_truthy(Support.sidebar())
  end)

  it("redirects files opened in the terminal panel to the editor", function()
    local editor_buf = vim.api.nvim_win_get_buf(editor)
    assert(Terminaut.create())
    local terminal = Terminaut.list()[1]
    local panel = vim.api.nvim_get_current_win()
    local file = vim.fn.bufadd(vim.fn.fnamemodify("lua/terminaut/Config.lua", ":p"))
    vim.fn.bufload(file)
    vim.api.nvim_win_set_buf(panel, file)
    assert.are.equal(terminal.buf, vim.api.nvim_win_get_buf(panel))
    assert.are.equal(file, vim.api.nvim_win_get_buf(editor))
    assert.is_true(vim.wait(1000, function()
      return vim.api.nvim_get_current_win() == editor
    end))
    assert.are.equal(-1, vim.fn.jobwait({ terminal.job }, 0)[1])
    vim.api.nvim_win_set_buf(editor, editor_buf)
  end)

  it("keeps the sidebar and selected terminal when switching buffers", function()
    local editor_buf = vim.api.nvim_win_get_buf(editor)
    local first = assert(Terminaut.create())
    local second = assert(Terminaut.create())
    local terminal = Terminaut.list()[2]
    local panel = vim.api.nvim_get_current_win()
    local sidebar = assert(Support.sidebar())
    local file = vim.fn.bufadd(vim.fn.fnamemodify("lua/terminaut/keys.lua", ":p"))
    vim.fn.bufload(file)
    vim.cmd("buffer " .. file)
    assert.are.equal(terminal.buf, vim.api.nvim_win_get_buf(panel))
    assert.are.equal(file, vim.api.nvim_win_get_buf(editor))
    assert.are.equal(second, Terminaut.current())
    assert.is_true(vim.api.nvim_win_is_valid(sidebar))
    assert(Terminaut.select(first))
    vim.wait(30)
    assert.are.equal(first, Terminaut.current())
    assert.are.equal(panel, vim.api.nvim_get_current_win())
    vim.api.nvim_win_set_buf(editor, editor_buf)
  end)

  it("redraws the terminal panel when focus moves to the editor", function()
    assert(Terminaut.create())
    local panel = vim.api.nvim_get_current_win()
    local redrawn, cursor_refreshed
    local original_redraw = vim.api.nvim__redraw
    local original_set_cursor = vim.api.nvim_win_set_cursor
    rawset(vim.api, "nvim__redraw", function(opts)
      redrawn = opts.win
    end)
    rawset(vim.api, "nvim_win_set_cursor", function(win, cursor)
      if win == panel then
        cursor_refreshed = cursor
      end
      return original_set_cursor(win, cursor)
    end)
    vim.api.nvim_set_current_win(editor)
    vim.api.nvim_exec_autocmds("WinEnter", { modeline = false })
    assert.is_true(vim.wait(1000, function()
      return redrawn == panel and cursor_refreshed ~= nil
    end))
    rawset(vim.api, "nvim__redraw", original_redraw)
    rawset(vim.api, "nvim_win_set_cursor", original_set_cursor)
    assert.are.equal(editor, vim.api.nvim_get_current_win())
  end)
end)

describe("panel keymaps", function()
  before_each(function()
    Support.cleanup()
  end)
  it("installs custom buffer-local mappings", function()
    local context
    Terminaut.setup({
      shell = { "sh" },
      keys = {
        hide = false,
        custom = {
          "<F7>",
          function(ctx)
            context = ctx
          end,
          mode = "n",
        },
      },
    })
    local id = assert(Terminaut.create())
    local buf = Terminaut.list()[1].buf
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
    local child = MiniTest.new_child_neovim()
    child.start({ "--cmd", "set rtp^=" .. vim.fn.fnameescape(vim.fn.getcwd()) })
    local ok, err = pcall(function()
      child.lua([[
        local Terminaut = require("terminaut")
        Terminaut.setup({
          shell = { "sh" },
          keys = {
            navigation = { "<C-l>", function()
              vim.schedule(function() vim.cmd.wincmd("l") end)
            end, mode = "t" },
          },
        })
        assert(Terminaut.create())
        assert(Terminaut.create())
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
      child.lua([[require("terminaut").setup({ auto_insert = false, shell = { "sh" } })]])
      child.cmd("wincmd k")
      child.api.nvim_set_current_win(panel)
      assert.are.equal("t", child.lua_get("vim.api.nvim_get_mode().mode"))
    end)
    child.stop()
    if not ok then
      error(err)
    end
  end)

  it("enters terminal mode after the winbar creates a terminal", function()
    local child = MiniTest.new_child_neovim()
    child.start({ "--cmd", "set rtp^=" .. vim.fn.fnameescape(vim.fn.getcwd()) })
    local ok, err = xpcall(function()
      child.lua([[
        vim.o.mouse = "a"
        require("terminaut").setup({ shell = { "sh" }, auto_insert = true })
        assert(require("terminaut").create())
      ]])
      assert.is_true(child.lua_get([[vim.wait(1000, function() return vim.api.nvim_get_mode().mode == "t" end)]]))
      child.lua([[vim.cmd.stopinsert(); require("terminaut.panel").new_terminal(0, 1, "l")]])
      local entered = vim.wait(1000, function()
        return child.lua_get([[#require("terminaut").list() == 2 and vim.api.nvim_get_mode().mode == "t"]])
      end, 10)
      if not entered then
        error(
          vim.inspect(child.lua_get([[{ count = #require("terminaut").list(), mode = vim.api.nvim_get_mode().mode }]]))
        )
      end
    end, debug.traceback)
    child.stop()
    if not ok then
      error(err)
    end
  end)

  it("respects disabled auto-insert when creating from the winbar", function()
    local child = MiniTest.new_child_neovim()
    child.start({ "--cmd", "set rtp^=" .. vim.fn.fnameescape(vim.fn.getcwd()) })
    local ok, err = pcall(function()
      child.lua([[
        require("terminaut").setup({ shell = { "sh" }, start_insert = false, auto_insert = false })
        assert(require("terminaut").create())
        require("terminaut.panel").new_terminal(0, 1, "l")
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
    local child = MiniTest.new_child_neovim()
    child.start({ "--cmd", "set rtp^=" .. vim.fn.fnameescape(vim.fn.getcwd()) })
    local ok, err = pcall(function()
      child.lua([[
        require("terminaut").setup({ shell = { "sh" }, auto_insert = true })
        _G.editor = vim.api.nvim_get_current_win()
        assert(require("terminaut").create())
      ]])
      assert.is_true(child.lua_get([[vim.wait(1000, function() return vim.api.nvim_get_mode().mode == "t" end)]]))
      child.lua([[
        vim.cmd.stopinsert()
        require("terminaut.panel").new_terminal(0, 1, "l")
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

  it("supports default and custom mappings", function()
    Terminaut.setup({
      shell = { "sh" },
      keys = {
        hide = { "x", "hide", mode = "n" },
        custom = { "z", function() end, mode = "n" },
      },
    })
    assert(Terminaut.create())
    local buf = Terminaut.list()[1].buf
    assert.is_truthy(Support.mapping(buf, "n", "x"))
    assert.is_truthy(Support.mapping(buf, "n", "z"))
    assert.is_nil(Support.mapping(buf, "n", "q"))
    assert.is_nil(Support.mapping(buf, "t", "<C-h>"))
    assert.is_nil(Support.mapping(buf, "t", "<C-j>"))
    local escape = assert(Support.mapping(buf, "t", "<Esc>"))
    assert.are.equal("<Esc>", escape())
    assert.are.equal("<C-\\><C-n>", escape())
    vim.wait(220)
    assert.are.equal("<Esc>", escape())
  end)

  it("hides the panel without stopping the shell", function()
    Terminaut.setup({ shell = { "sh" } })
    assert(Terminaut.create())
    local terminal = Terminaut.list()[1]
    assert(Support.mapping(terminal.buf, "n", "q"))()
    assert.are.equal(-1, vim.fn.bufwinid(terminal.buf))
    assert.are.equal(-1, vim.fn.jobwait({ terminal.job }, 0)[1])
  end)

  it("opens the file under the terminal cursor", function()
    local child = MiniTest.new_child_neovim()
    child.start({ "--cmd", "set rtp^=" .. vim.fn.fnameescape(vim.fn.getcwd()) })
    local ok, err = pcall(function()
      child.lua([[
        local Terminaut = require("terminaut")
        Terminaut.setup({ shell = { "sh", "-c", "printf tests/panel_spec.lua" }, auto_insert = false, auto_close = false })
        _G.test_id = assert(Terminaut.create())
      ]])
      assert.is_true(child.lua_get([[vim.wait(3000, function() return require("terminaut").list()[1].exited end)]]))
      child.lua([[
        local Terminaut = require("terminaut")
        local buf = Terminaut.list()[1].buf
        vim.api.nvim_win_set_cursor(0, { 1, 0 })
        for _, map in ipairs(vim.api.nvim_buf_get_keymap(buf, "n")) do
          if map.lhs == "gf" then map.callback() end
        end
      ]])
      assert.is_true(child.lua_get([[vim.wait(1000, function() return vim.fn.expand("%:t") == "panel_spec.lua" end)]]))
      assert.is_true(child.lua_get([[vim.api.nvim_buf_is_valid(require("terminaut").list()[1].buf)]]))
    end)
    child.stop()
    if not ok then
      error(err)
    end
  end)
end)

describe("panel winbar mouse", function()
  it("opens the shell picker on a right click", function()
    with_terminal(true, function(job, channel, eval)
      vim.rpcrequest(
        channel,
        "nvim_exec_lua",
        [[
        rawset(vim.fn, "exepath", function()
          return ""
        end)
        require("terminaut").setup({ shell = {
          "sh",
        }, profiles = { { name = "Test shell", cmd = { "sh" } } } })
        rawset(vim.ui, "select", function(items, _, callback)
          _G.shell_choices = items
          _G.choose_shell = callback
        end)
      ]],
        {}
      )
      local pos = eval("vim.fn.win_screenpos(vim.fn.win_getid())")
      local width = eval("vim.api.nvim_win_get_width(0)")
      local x, y = pos[2] + width - 2, pos[1]
      vim.fn.chansend(job, ("\27[<2;%d;%dM\27[<2;%d;%dm"):format(x, y, x, y))
      assert.is_true(vim.wait(3000, function()
        return eval("_G.shell_choices ~= nil")
      end, 20))
      assert.are.equal("Test shell", eval("_G.shell_choices[1].name"))
      assert.are.equal(1, eval('#require("terminaut").list()'))
      vim.rpcrequest(channel, "nvim_exec_lua", "_G.choose_shell(nil)", {})
      assert.are.equal(1, eval('#require("terminaut").list()'))
      vim.rpcrequest(channel, "nvim_exec_lua", "_G.choose_shell(_G.shell_choices[1])", {})
      assert.is_true(vim.wait(3000, function()
        return eval('#require("terminaut").list() == 2')
      end, 20))
      assert.are.equal("Test shell", eval('require("terminaut").list()[2].name'))
    end)
  end)

  for _, start_insert_value in ipairs({ true, false }) do
    local start_insert = start_insert_value
    it("respects start_insert=" .. tostring(start_insert) .. " after mouse release", function()
      with_terminal(true, function(job, _, eval)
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
          return eval(start_insert and 'vim.api.nvim_get_mode().mode == "t"' or 'vim.api.nvim_get_mode().mode ~= "t"')
        end, 20))
      end, nil, start_insert)
    end)
  end
  it("uses start_insert on creation and auto_insert when refocusing", function()
    with_terminal(true, function(_, channel, eval)
      assert.are_not.equal("t", eval("vim.api.nvim_get_mode().mode"))
      vim.rpcrequest(
        channel,
        "nvim_exec_lua",
        [[
        vim.api.nvim_set_current_win(_G.test_editor)
        require("terminaut").select(require("terminaut").current())
      ]],
        {}
      )
      assert.is_true(vim.wait(1000, function()
        return eval('vim.api.nvim_get_mode().mode == "t"')
      end, 20))
    end, nil, true, false)
  end)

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

  it("does not steal focus after click release", function()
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
  for _, case_value in ipairs(cases) do
    local case = case_value
    it(
      ("respects global=%s and override=%s after selection"):format(tostring(case.global), tostring(case.override)),
      function()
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
            return eval(
              case.expected and 'vim.api.nvim_get_mode().mode == "t"' or 'vim.api.nvim_get_mode().mode ~= "t"'
            )
          end, 20))
          assert.is_true(eval('vim.api.nvim_get_current_buf() == require("terminaut").list()[1].buf'))
        end, case.override)
      end
    )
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

  for _, offset_value in ipairs({ 1, 20 }) do
    local offset = offset_value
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
  for _, target_name_value in ipairs({ "editor", "terminal" }) do
    local target_name = target_name_value
    it("lets a click focus the " .. target_name .. " after returning to Neovim", function()
      with_terminal(true, function(job, channel, eval)
        vim.rpcrequest(channel, "nvim_exec_lua", 'assert(require("terminaut").create())', {})
        local panel = eval("vim.api.nvim_get_current_win()")
        local editor_window = eval("_G.test_editor")
        vim.rpcrequest(
          channel,
          "nvim_exec_lua",
          [[
          vim.api.nvim_buf_set_lines(vim.api.nvim_win_get_buf(_G.test_editor), 0, -1, false,
            { "first line", "second line", "third line", "fourth line" })
        ]],
          {}
        )
        local sidebar = eval([[(function()
          for _, win in ipairs(vim.api.nvim_list_wins()) do
            if vim.bo[vim.api.nvim_win_get_buf(win)].filetype == "terminaut" then return win end
          end
        end)()]])
        vim.rpcrequest(channel, "nvim_set_current_win", sidebar)
        vim.fn.chansend(job, "\27[O\27[I")
        local target = target_name == "editor" and editor_window or panel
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
