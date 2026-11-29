---@module "luassert"

local term = require("terminaut")
local ui = require("terminaut.ui")
local helpers = require("helpers")

describe("terminal panel", function()
  local editor, original_opts, getmousepos
  before_each(function()
    editor = vim.api.nvim_get_current_win()
    original_opts = {
      number = vim.wo.number,
      relativenumber = vim.wo.relativenumber,
      list = vim.wo.list,
    }
    getmousepos = vim.fn.getmousepos
    assert(term.setup({ shell = { default = { "sh" } }, auto_insert = false }))
  end)
  after_each(function()
    vim.fn.getmousepos = getmousepos
    helpers.cleanup()
    if vim.api.nvim_win_is_valid(editor) then
      vim.wo[editor].number = original_opts.number
      vim.wo[editor].relativenumber = original_opts.relativenumber
      vim.wo[editor].list = original_opts.list
    end
  end)

  it("shows a themed winbar only for a single terminal", function()
    local id = assert(term.create(nil, { name = "shell" }))
    local panel = vim.api.nvim_get_current_win()
    local winbar = vim.api.nvim_eval_statusline(vim.wo[panel].winbar, {
      winid = panel,
      use_winbar = true,
      highlights = true,
    })
    assert.is_truthy(winbar.str:find(" shell  ", 1, true))
    local title = false
    for _, highlight in ipairs(winbar.highlights) do
      title = title or highlight.group == "Title"
    end
    assert.is_true(title)
    assert.is_nil(helpers.sidebar())
    assert(term.rename(id, "100% shell"))
    winbar = vim.api.nvim_eval_statusline(vim.wo[panel].winbar, { winid = panel, use_winbar = true })
    assert.is_truthy(winbar.str:find("100% shell", 1, true))
    assert(term.create())
    local sidebar = assert(helpers.sidebar())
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
      assert.is_truthy(line:find("  ", 1, true))
    end
    assert.are.equal("", vim.wo[panel].winbar)
    assert(term.close(term.current()))
    assert.is_nil(helpers.sidebar())
    assert.is_truthy(vim.wo[panel].winbar:find("", 1, true))
  end)

  it("creates a terminal from the winbar callback", function()
    assert(term.create())
    ui.new_terminal(0, 1, "l")
    assert.is_true(vim.wait(1000, function()
      return #term.list() == 2
    end))
    assert.is_truthy(helpers.sidebar())
  end)

  it("creates a default terminal with a from the sidebar", function()
    assert(term.create())
    assert(term.create())
    local sidebar = assert(helpers.sidebar())
    assert(helpers.mapping(vim.api.nvim_win_get_buf(sidebar), "n", "a"))()
    assert.is_true(vim.wait(1000, function()
      return #term.list() == 3
    end))
    assert.are.equal("sh", term.list()[3].name)
  end)

  it("opens the shell picker with A from the sidebar", function()
    assert(term.setup({
      shell = { default = { "sh" }, detect = false, profiles = {
        { name = "Picked shell", cmd = { "sh" } },
      } },
    }))
    assert(term.create())
    assert(term.create())
    local selected
    local select = vim.ui.select
    vim.ui.select = function(items, opts, callback)
      selected = { items = items, prompt = opts.prompt }
      callback(items[1])
    end
    local sidebar = assert(helpers.sidebar())
    assert(helpers.mapping(vim.api.nvim_win_get_buf(sidebar), "n", "A"))()
    assert.is_true(vim.wait(1000, function()
      return #term.list() == 3
    end))
    vim.ui.select = select
    assert.are.equal("Select shell", selected.prompt)
    assert.are.equal("Picked shell", term.list()[3].name)
  end)

  it("renames and deletes the terminal under the sidebar cursor", function()
    local first = assert(term.create())
    local second = assert(term.create())
    local sidebar = assert(helpers.sidebar())
    local buf = vim.api.nvim_win_get_buf(sidebar)
    vim.api.nvim_win_set_cursor(sidebar, { 1, 0 })

    local input = vim.ui.input
    vim.ui.input = function(opts, callback)
      assert.are.equal("sh", opts.default)
      callback("renamed")
    end
    assert(helpers.mapping(buf, "n", "r"))()
    vim.ui.input = input
    assert.are.equal("renamed", term.list()[1].name)

    assert(helpers.mapping(buf, "n", "d"))()
    assert.are.equal(1, #term.list())
    assert.are.equal(second, term.list()[1].id)
    assert.is_nil(term.get(first))
  end)

  it("asks before deleting a terminal with a running child process", function()
    local first = assert(term.create())
    assert(term.create())
    local Terminal = require("terminaut.terminal")
    local has_child_process = Terminal.has_child_process
    local select = vim.ui.select
    Terminal.has_child_process = function(id) return id == first end
    local choice
    vim.ui.select = function(items, opts, callback)
      choice = { items = items, prompt = opts.prompt }
      callback("No")
    end
    local sidebar = assert(helpers.sidebar())
    local buf = vim.api.nvim_win_get_buf(sidebar)
    vim.api.nvim_win_set_cursor(sidebar, { 1, 0 })
    assert(helpers.mapping(buf, "n", "d"))()
    assert.are.equal(first, term.list()[1].id)
    assert.are.equal("Yes", choice.items[1])
    assert.are.equal("No", choice.items[2])
    assert.is_truthy(choice.prompt:find("process is still running", 1, true))

    vim.ui.select = function(_, _, callback) callback("Yes") end
    assert(helpers.mapping(buf, "n", "d"))()
    Terminal.has_child_process = has_child_process
    vim.ui.select = select
    assert.are.equal(1, #term.list())
    assert.are_not.equal(first, term.list()[1].id)
  end)

  it("preserves editor options while removing terminal gutters", function()
    vim.wo.number, vim.wo.relativenumber, vim.wo.list = true, true, true
    assert(term.create())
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
      assert(term.create())
      assert(term.create())
      local sidebar = assert(helpers.sidebar())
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
    if not ok then error(err) end
  end)

  it("selects terminals with sidebar keyboard and mouse callbacks", function()
    local first = assert(term.create())
    local second = assert(term.create())
    local sidebar = assert(helpers.sidebar())
    local buf = vim.api.nvim_win_get_buf(sidebar)
    vim.api.nvim_win_set_cursor(sidebar, { 1, 0 })
    assert(helpers.mapping(buf, "n", "<CR>"))()
    assert.are.equal(first, term.current())
    vim.fn.getmousepos = function() return { winid = sidebar, line = 2 } end
    assert(helpers.mapping(buf, "n", "<LeftMouse>"))()
    assert.are.equal(first, term.current())
    assert.are.equal(2, vim.api.nvim_win_get_cursor(sidebar)[1])
    assert(helpers.mapping(buf, "n", "<2-LeftMouse>"))()
    vim.fn.getmousepos = getmousepos
    assert.are.equal(second, term.current())
  end)

  it("hides the panel when the sidebar is closed externally", function()
    assert(term.create())
    assert(term.create())
    local panel = vim.api.nvim_get_current_win()
    vim.api.nvim_win_close(assert(helpers.sidebar()), true)
    assert.is_true(vim.wait(1000, function()
      return not vim.api.nvim_win_is_valid(panel)
    end))
    assert(term.show())
    assert.is_truthy(helpers.sidebar())
  end)

  it("redirects files opened in the terminal panel to the editor", function()
    local editor_buf = vim.api.nvim_win_get_buf(editor)
    assert(term.create())
    local terminal = term.list()[1]
    local panel = vim.api.nvim_get_current_win()
    local file = vim.fn.bufadd(vim.fn.fnamemodify("lua/terminaut/config.lua", ":p"))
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
    local first = assert(term.create())
    local second = assert(term.create())
    local terminal = term.list()[2]
    local panel = vim.api.nvim_get_current_win()
    local sidebar = assert(helpers.sidebar())
    local file = vim.fn.bufadd(vim.fn.fnamemodify("lua/terminaut/keys.lua", ":p"))
    vim.fn.bufload(file)
    vim.cmd("buffer " .. file)
    assert.are.equal(terminal.buf, vim.api.nvim_win_get_buf(panel))
    assert.are.equal(file, vim.api.nvim_win_get_buf(editor))
    assert.are.equal(second, term.current())
    assert.is_true(vim.api.nvim_win_is_valid(sidebar))
    assert(term.select(first))
    vim.wait(30)
    assert.are.equal(first, term.current())
    assert.are.equal(panel, vim.api.nvim_get_current_win())
    vim.api.nvim_win_set_buf(editor, editor_buf)
  end)
end)
