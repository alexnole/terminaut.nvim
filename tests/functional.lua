vim.opt.rtp:prepend(vim.fn.getcwd())
require("termorph.terminal")
assert(not package.loaded["termorph.ui"], "terminal module must not load the UI")
local termorph = require("termorph")
termorph.setup({ shell = { "sh" }, height = 8, sidebar = { width = 18, position = "right" } })
assert(require("termorph.config").mappings == nil)
assert(vim.deep_equal(vim.fn.getcompletion("Termorph ", "cmdline"), {
  "close", "hide", "move", "new", "rename", "select", "show", "toggle",
}))

local editor = vim.api.nvim_get_current_win()
vim.wo[editor].number = true
vim.wo[editor].relativenumber = true
vim.wo[editor].list = true
vim.wo[editor].listchars = "trail:-"
vim.wo[editor].signcolumn = "yes"
vim.wo[editor].foldcolumn = "1"
vim.wo[editor].statuscolumn = "%l"
vim.wo[editor].winbar = "Editor"
local function assert_terminal_appearance()
  local win = vim.api.nvim_get_current_win()
  assert(not vim.wo[win].number and not vim.wo[win].relativenumber)
  assert(not vim.wo[win].list)
  assert(vim.wo[win].signcolumn == "no" and vim.wo[win].foldcolumn == "0")
  assert(vim.wo[win].statuscolumn == "")
  if #termorph.list() == 1 then
    assert(vim.wo[win].winbar:find("", 1, true))
    assert(vim.wo[win].winbar:find("", 1, true))
  else
    assert(vim.wo[win].winbar == "")
  end
  assert(vim.wo[editor].number and vim.wo[editor].relativenumber)
  assert(vim.wo[editor].list)
  assert(vim.wo[editor].statuscolumn == "%l" and vim.wo[editor].winbar == "Editor")
end
local function find_sidebar()
  for _, win in ipairs(vim.api.nvim_list_wins()) do
    if vim.bo[vim.api.nvim_win_get_buf(win)].filetype == "termorph" then
      return win
    end
  end
end
local a = termorph.create(nil, { name = "bash" })
assert_terminal_appearance()
local single_panel = vim.api.nvim_get_current_win()
assert(not find_sidebar())
local rendered = vim.api.nvim_eval_statusline(vim.wo[single_panel].winbar, {
  winid = single_panel,
  use_winbar = true,
  highlights = true,
})
assert(rendered.str:find(" bash  ", 1, true))
local title_count = 0
for _, highlight in ipairs(rendered.highlights) do
  if highlight.group == "Title" then
    title_count = title_count + 1
  end
end
assert(title_count == 1)
assert(termorph.rename(a, "100% shell"))
rendered = vim.api.nvim_eval_statusline(vim.wo[single_panel].winbar, { winid = single_panel, use_winbar = true })
assert(rendered.str:find(" 100% shell  ", 1, true))
assert(termorph.rename(a, "bash"))
require("termorph.ui").new_terminal(0, 1, "r")
vim.wait(20)
assert(#termorph.list() == 1)
local b = termorph.create(nil, { name = "bash" })
assert_terminal_appearance()
assert(vim.api.nvim_get_current_win() == single_panel)
assert(a ~= b)
assert(#termorph.list() == 2)
local first = termorph.list()[1]
assert(first.name == "bash")
local second = termorph.list()[2]
local panel = vim.api.nvim_get_current_win()
local sidebar = find_sidebar()
assert(sidebar)
local sidebar_maps = {}
for _, map in ipairs(vim.api.nvim_buf_get_keymap(vim.api.nvim_win_get_buf(sidebar), "n")) do
  sidebar_maps[map.lhs:lower()] = map.callback
end
vim.api.nvim_win_set_cursor(sidebar, { 1, 0 })
assert(sidebar_maps["<cr>"])()
assert(termorph.current() == a)
local getmousepos = vim.fn.getmousepos
vim.fn.getmousepos = function()
  return { winid = sidebar, line = 2 }
end
assert(sidebar_maps["<leftmouse>"])()
vim.fn.getmousepos = getmousepos
assert(termorph.current() == b)
vim.api.nvim_win_close(sidebar, true)
assert(vim.wait(1000, function()
  return not vim.api.nvim_win_is_valid(panel)
end))
assert(termorph.show())
for _, map in ipairs(vim.api.nvim_buf_get_keymap(second.buf, "n")) do
  if map.lhs == "q" then
    map.callback()
  end
end
assert(vim.fn.jobwait({ second.job }, 0)[1] == -1)
assert(termorph.show())
local ok, err = termorph.rename(a, "")
assert(ok == nil and err:match("name"))
ok, err = termorph.move(a, 0)
assert(ok == nil and err:match("position"))
ok, err = termorph.close(9999)
assert(ok == nil and err:match("unknown terminal"))
ok, err = termorph.create(nil, { name = "\n" })
assert(ok == nil and err:match("name"))
assert(#termorph.list() == 2 and termorph.current() == b)
local setup_notification
local original_notify = vim.notify
vim.notify = function(msg, level, opts)
  setup_notification = { msg = msg, level = level, title = opts.title }
end
ok, err = termorph.setup({ height = 0 })
vim.notify = original_notify
assert(ok == nil and err:match("height"))
assert(setup_notification.msg == err and setup_notification.level == vim.log.levels.ERROR)
assert(setup_notification.title == "Termorph")
assert(require("termorph.config").opts.height == 8)
local notifications = {}
local notify = vim.notify
vim.notify = function(msg)
  notifications[#notifications + 1] = msg
end
vim.cmd("Termorph close invalid")
vim.cmd("Termorph select")
vim.cmd("Termorph move 1 invalid")
vim.notify = notify
assert(#notifications == 3)
assert(#termorph.list() == 2 and termorph.current() == b)
assert(termorph.setup({ shell = { "/nonexistent/termorph-shell" } }))
ok, err = termorph.create(nil, { name = "failure" })
assert(ok == nil and err:match("failed to start"))
assert(#termorph.list() == 2 and termorph.current() == b)
assert(termorph.setup({ shell = { "sh" }, height = 8, sidebar = { width = 18, position = "right" } }))
termorph.rename(a, "server")
termorph.move(a, 2)
assert(termorph.list()[2].id == a)
termorph.select(a)
termorph.hide()
assert(vim.api.nvim_buf_is_valid(first.buf))
assert(vim.fn.jobwait({ first.job }, 0)[1] == -1)
termorph.show()
assert_terminal_appearance()
assert(termorph.current() == a)
termorph.close(a)
assert(termorph.current() == b)
assert(not find_sidebar())
assert(vim.api.nvim_get_current_buf() == second.buf)
assert(vim.fn.jobwait({ second.job }, 0)[1] == -1)
assert(not vim.api.nvim_buf_is_valid(first.buf))
termorph.close(b)
assert(#termorph.list() == 0)

local clickable = assert(termorph.create())
require("termorph.ui").new_terminal(0, 1, "l")
assert(vim.wait(1000, function()
  return #termorph.list() == 2
end))
assert(find_sidebar() and vim.wo[vim.api.nvim_get_current_win()].winbar == "")
termorph.close(termorph.current())
assert(termorph.current() == clickable and not find_sidebar())
assert(vim.wo[vim.api.nvim_get_current_win()].winbar:find("", 1, true))
termorph.close(clickable)

assert(termorph.setup({ shell = { "/bin/sh", "-i" } }))
local unnamed = assert(termorph.create())
assert(termorph.list()[1].name == "sh" and not find_sidebar())
local unnamed_panel = vim.api.nvim_get_current_win()
assert(termorph.toggle())
assert(not vim.api.nvim_win_is_valid(unnamed_panel))
assert(termorph.toggle())
assert(not find_sidebar())
termorph.close(unnamed)
assert(termorph.setup({ shell = "/bin/sh -i" }))
unnamed = assert(termorph.create({ "sh", "-c", "exit 0" }))
assert(termorph.list()[1].name == "sh")
termorph.close(unnamed)

vim.cmd("Termorph new")
assert(termorph.list()[1].name == "sh")
vim.cmd("Termorph hide")
vim.cmd("Termorph show")
vim.cmd("Termorph toggle")
vim.cmd("Termorph toggle")
vim.cmd("Termorph rename renamed")
assert(termorph.list()[1].name == "renamed")
vim.cmd("Termorph close")
assert(#termorph.list() == 0)

termorph.setup({ shell = { "sh", "-c", "printf done; exit 7" } })
local exited = termorph.create(nil, { name = "finished" })
assert(vim.wait(3000, function()
  return termorph.list()[1].exited
end))
assert(termorph.list()[1].status == 7)
assert(termorph.current() == exited)
termorph.close(exited)

assert(termorph.setup({ shell = { "sh" }, auto_insert = true }))
local option_id = assert(termorph.create({ "sh", "-c", 'printf "%s|%s" "$PWD" "$TERMORPH_TEST"' }, {
  name = "options",
  cwd = "/",
  env = { TERMORPH_TEST = "works" },
  auto_insert = false,
}))
local option_buf = termorph.list()[1].buf
assert(vim.wait(3000, function()
  return termorph.list()[1].exited
end))
assert(table.concat(vim.api.nvim_buf_get_lines(option_buf, 0, -1, false), "\n"):find("/|works", 1, true))
assert(termorph.current() == option_id)
termorph.close(option_id)
local remaining = assert(termorph.create(nil, { name = "remaining" }))
local auto = assert(termorph.create({ "sh", "-c", "exit 0" }, { auto_close = true }))
assert(vim.wait(3000, function()
  return #termorph.list() == 1
end))
assert(termorph.current() == remaining and termorph.list()[1].id ~= auto)
assert(not find_sidebar())
assert(vim.api.nvim_get_current_buf() == termorph.list()[1].buf)
termorph.close(remaining)
assert(termorph.create({ "sh", "-c", "exit 0" }, { auto_close = true }))
assert(vim.wait(3000, function()
  return #termorph.list() == 0
end))
assert(termorph.setup({ shell = { "sh" }, auto_close = true }))
assert(termorph.create({ "sh", "-c", "exit 0" }))
assert(vim.wait(3000, function()
  return #termorph.list() == 0
end))
local retained = assert(termorph.create({ "sh", "-c", "exit 0" }, { auto_close = false }))
assert(vim.wait(3000, function()
  return #termorph.list() == 1 and termorph.list()[1].exited
end))
assert(termorph.current() == retained)
termorph.close(retained)
termorph.setup({ shell = { "sh" }, sidebar = { position = "left" } })
local external = termorph.create(nil, { name = "external" })
local external_buf = termorph.list()[1].buf
vim.api.nvim_buf_delete(external_buf, { force = true })
assert(vim.wait(1000, function()
  return #termorph.list() == 0
end))
vim.wait(50)
assert(termorph.current() == nil)
ok, err = termorph.select(external)
assert(ok == nil and err:match("unknown terminal"))

assert(termorph.setup({ shell = { "sh", "-c", "printf tests/keys.lua" } }))
local keys_id = assert(termorph.create(nil, { name = "keys" }))
local keys_buf = termorph.list()[1].buf
assert(vim.wait(3000, function()
  return termorph.list()[1].exited
end))
local function mapping(mode, lhs)
  for _, map in ipairs(vim.api.nvim_buf_get_keymap(keys_buf, mode)) do
    if map.lhs:lower() == lhs:lower() then
      return map.callback
    end
  end
end
local escape = assert(mapping("t", "<Esc>"))
assert(escape() == "<Esc>")
assert(escape() == "<C-\\><C-n>")
vim.wait(220)
assert(escape() == "<Esc>")
assert(mapping("n", "q"))
assert(mapping("n", "gf"))
mapping("n", "q")()
assert(vim.api.nvim_buf_is_valid(keys_buf))
assert(termorph.show())
vim.api.nvim_win_set_cursor(0, { 1, 0 })
mapping("n", "gf")()
assert(vim.wait(1000, function()
  return vim.fn.expand("%:t") == "keys.lua"
end))
assert(vim.api.nvim_buf_is_valid(keys_buf))
termorph.close(keys_id)

assert(termorph.setup({
  shell = { "sh" },
  keys = {
    hide = { "x" },
    custom = { "z", function() end, mode = "n" },
  },
}))
local custom_id = assert(termorph.create(nil, { name = "custom" }))
local custom_buf = termorph.list()[1].buf
local function has_map(mode, lhs)
  for _, map in ipairs(vim.api.nvim_buf_get_keymap(custom_buf, mode)) do
    if map.lhs:lower() == lhs:lower() then
      return true
    end
  end
  return false
end
assert(has_map("n", "x") and not has_map("n", "q"))
assert(has_map("n", "z") and not has_map("t", "<C-h>"))
assert(not has_map("t", "<C-j>"))
termorph.close(custom_id)
local before_legacy_conflict = require("termorph.config").opts
ok, err = termorph.setup({ keys = { hide = { "x" }, q = "hide" } })
assert(not ok and err:match("cannot configure both"))
assert(require("termorph.config").opts == before_legacy_conflict)
ok, err = termorph.setup({ keys = { custom = { "x" } } })
assert(not ok and err:match("requires an action"))

local context
assert(termorph.setup({
  shell = { "sh" },
  keys = {
    q = false,
    gf = { "gF", "open_file" },
    ["<F7>"] = function(ctx)
      context = ctx
    end,
    example = { "<F8>", "hide", mode = { "n", "t" } },
  },
}))
local context_id = assert(termorph.create(nil, { name = "context" }))
local context_buf = termorph.list()[1].buf
for _, map in ipairs(vim.api.nvim_buf_get_keymap(context_buf, "n")) do
  if map.lhs == "<F7>" then
    map.callback()
  end
end
assert(context and context.id == context_id and context.buf == context_buf)
local before = require("termorph.config").opts
ok, err = termorph.setup({ keys = { duplicate = { "q", "hide" } } })
assert(not ok and err:match("duplicate key mapping"))
assert(require("termorph.config").opts == before)
ok, err = termorph.setup({ keys = { custom = { "x", "hide", invalid_option = true } } })
assert(not ok and err:match("invalid key option"))
assert(require("termorph.config").opts == before)
termorph.close(context_id)

assert(termorph.setup({ shell = { "sh" }, auto_insert = false }))
local identity_opts = { cwd = "/", env = { TERMORPH_ID = "one" }, count = 3 }
assert(termorph.focus(nil, identity_opts))
local identity_id = termorph.current()
local identity_buf = termorph.list()[1].buf
assert(termorph.focus(nil, identity_opts))
assert(vim.fn.bufwinid(identity_buf) == -1)
assert(termorph.focus(nil, identity_opts))
assert(termorph.current() == identity_id and #termorph.list() == 1)
vim.api.nvim_set_current_win(editor)
assert(termorph.focus(nil, identity_opts))
assert(vim.api.nvim_get_current_buf() == identity_buf)
vim.api.nvim_set_current_win(editor)
assert(termorph.toggle(nil, identity_opts))
assert(vim.fn.bufwinid(identity_buf) == -1)
assert(termorph.toggle(nil, { cwd = "/", env = { TERMORPH_ID = "two" }, count = 3 }))
assert(#termorph.list() == 2)
assert(termorph.focus(nil, { cwd = "/", env = { TERMORPH_ID = "one" }, count = 4 }))
assert(#termorph.list() == 3)
for _, item in ipairs(termorph.list()) do
  termorph.close(item.id)
end
assert(termorph.focus({ "sh", "-c", "printf test" }, { count = 6 }))
local command_id = termorph.current()
assert(vim.wait(3000, function()
  return termorph.list()[1].exited
end))
assert(termorph.focus({ "sh", "-c", "printf test" }, { count = 6 }))
assert(termorph.focus({ "sh", "-c", "printf test" }, { count = 6 }))
assert(termorph.current() == command_id and #termorph.list() == 1)
termorph.close(command_id)
local duplicate_a = assert(termorph.create(nil, { count = 12 }))
local duplicate_b = assert(termorph.create(nil, { count = 12 }))
assert(duplicate_a ~= duplicate_b and #termorph.list() == 2)
termorph.close(duplicate_a)
termorph.close(duplicate_b)
local command_notifications = {}
local saved_notify = vim.notify
vim.notify = function(msg)
  command_notifications[#command_notifications + 1] = msg
end
vim.cmd("Termorph new unexpected")
vim.notify = saved_notify
assert(#command_notifications == 1 and command_notifications[1]:match("usage: Termorph new"))
assert(#termorph.list() == 0)

assert(termorph.setup({ shell = { "sh" } }))
local original = assert(termorph.create(nil, { name = "original" }))
local keys_module = require("termorph.keys")
local setup_keys = keys_module.setup_terminal
keys_module.setup_terminal = function()
  error("simulated mapping failure")
end
ok, err = termorph.create(nil, { name = "failure" })
keys_module.setup_terminal = setup_keys
assert(not ok and err:match("failed to configure terminal keys"))
assert(#termorph.list() == 1 and termorph.current() == original)
termorph.close(original)
print("termorph functional tests passed")
vim.cmd("qa!")
