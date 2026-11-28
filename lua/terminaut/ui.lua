local Config = require("terminaut.config")
local Terminal = require("terminaut.terminal")
local Keys = require("terminaut.keys")

local M = {}
local panel, sidebar, sidebar_buf, editor
local hiding = false
local restoring_panel = false
local focus_generation = 0
local create_sidebar, watch_windows
local mouse_click_ns = vim.api.nvim_create_namespace("terminaut_mouse_click")

local function valid(win)
  return win and vim.api.nvim_win_is_valid(win)
end

local function close(win)
  if valid(win) then
    pcall(vim.api.nvim_win_close, win, true)
  end
end

---@param win integer
local function clean_window(win)
  local wo = vim.wo[win]
  wo.number = false
  wo.relativenumber = false
  wo.signcolumn = "no"
  wo.foldcolumn = "0"
  wo.statuscolumn = ""
  wo.winbar = ""
end

local function setup_sidebar_highlight()
  local group = vim.api.nvim_get_hl(0, { name = "CursorLine", link = false }).bg
    and "CursorLine" or "PmenuSel"
  local existing = vim.api.nvim_get_hl(0, { name = "TerminautCursorLine", link = true })
  if not next(existing) or existing.link == "CursorLine" or existing.link == "PmenuSel"
  then
    vim.api.nvim_set_hl(0, "TerminautCursorLine", { link = group })
  end
end

---@param terminal_id fun(): integer?
local function enter_after_mouse_release(terminal_id)
  local clicked_panel = panel
  vim.on_key(function(_, typed)
    if not vim.fn.keytrans(typed or ""):match("^<%d*%-?LeftRelease>$") then
      return
    end
    vim.on_key(nil, mouse_click_ns)
    vim.schedule(function()
      local id = terminal_id()
      local terminal = id and Terminal.get(id)
      if terminal and Terminal.auto_insert_enabled(id)
        and not terminal.exited
        and valid(clicked_panel) and panel == clicked_panel
        and Terminal.current == id
        and vim.api.nvim_get_current_win() == clicked_panel
        and vim.api.nvim_get_current_buf() == terminal.buf
        and vim.api.nvim_get_mode().mode:sub(1, 1) == "n"
      then
        vim.cmd.startinsert()
      end
    end)
  end, mouse_click_ns)
end

local function select_line(mouse)
  local entry = Terminal.list()[vim.api.nvim_win_get_cursor(sidebar)[1]]
  if entry then
    if mouse then
      enter_after_mouse_release(function() return entry.id end)
    end
    Terminal.select(entry.id)
  end
end

--- Create a terminal when the winbar's plus button is clicked.
---@param _ integer
---@param _ integer
---@param button string
function M.new_terminal(_, _, button)
  if button == "r" then
    vim.schedule(function()
      local profiles = require("terminaut.shells").list()
      if #profiles == 0 then
        vim.notify("No shell profiles available", vim.log.levels.WARN, { title = "Terminaut" })
        return
      end
      vim.ui.select(profiles, {
        prompt = "Select shell",
        format_item = function(profile) return profile.name end,
      }, function(profile)
        if not profile then return end
        local id, err = Terminal.create(profile.cmd, { name = profile.name, env = profile.env })
        if not id then vim.notify(err, vim.log.levels.ERROR, { title = "Terminaut" }) end
      end)
    end)
    return
  end
  if button ~= "l" then
    return
  end
  local created
  enter_after_mouse_release(function() return created end)
  vim.schedule(function()
    local id, err = Terminal.create()
    created = id
    if not id then
      vim.on_key(nil, mouse_click_ns)
      vim.notify(err, vim.log.levels.ERROR, { title = "Terminaut" })
    end
  end)
end

--- Focus the sidebar when its winbar is clicked.
---@param _ integer
---@param _ integer
---@param button string
function M.focus_sidebar(_, _, button)
  if button ~= "l" or not valid(sidebar) then
    return
  end
  local clicked_sidebar = sidebar
  vim.schedule(function()
    if sidebar == clicked_sidebar and valid(clicked_sidebar) then
      vim.api.nvim_set_current_win(clicked_sidebar)
      vim.cmd.stopinsert()
    end
  end)
end

function M.refresh()
  if not valid(panel) then
    return
  end
  local current = Terminal.get(Terminal.current)
  if not current then
    return M.hide()
  end
  if vim.api.nvim_win_get_buf(panel) ~= current.buf then
    vim.api.nvim_win_set_buf(panel, current.buf)
  end
  local terminals = Terminal.list()
  if #terminals < 2 then
    if valid(sidebar) then
      hiding = true
      close(sidebar)
      sidebar, sidebar_buf = nil, nil
      hiding = false
      watch_windows()
    end
    local name = current.name:gsub("%%", "%%%%")
    vim.wo[panel].winbar = "%=%#Title# " .. name
      .. "  %@v:lua.require'terminaut.ui'.new_terminal@%X%* "
    return
  end
  vim.wo[panel].winbar = ""
  if not valid(sidebar) then
    vim.api.nvim_win_call(panel, create_sidebar)
    watch_windows()
  end
  local lines, selected = {}, 1
  for i, terminal in ipairs(terminals) do
    lines[i] = "  " .. terminal.name .. (terminal.exited and " [exited]" or "")
    if terminal.id == Terminal.current then
      selected = i
    end
  end
  vim.bo[sidebar_buf].modifiable = true
  vim.api.nvim_buf_set_lines(sidebar_buf, 0, -1, false, lines)
  vim.bo[sidebar_buf].modifiable = false
  vim.api.nvim_win_set_cursor(sidebar, { selected, 0 })
end

local function create_panel()
  editor = vim.api.nvim_get_current_win()
  vim.cmd("botright " .. Config.opts.height .. "split")
  panel = vim.api.nvim_get_current_win()
  vim.api.nvim_win_set_buf(panel, Terminal.get(Terminal.current).buf)
  clean_window(panel)
  vim.wo[panel].list = false
end

local function editor_window(file)
  local windows = vim.api.nvim_tabpage_list_wins(0)
  for _, win in ipairs(windows) do
    if win ~= panel and win ~= sidebar and vim.api.nvim_win_get_config(win).relative == ""
      and vim.api.nvim_win_get_buf(win) == file
    then
      return win
    end
  end
  if valid(editor) and vim.api.nvim_win_get_tabpage(editor) == vim.api.nvim_get_current_tabpage()
    and vim.api.nvim_win_get_config(editor).relative == ""
    and vim.bo[vim.api.nvim_win_get_buf(editor)].buftype == ""
  then
    return editor
  end
  for _, win in ipairs(windows) do
    if win ~= panel and win ~= sidebar and vim.api.nvim_win_get_config(win).relative == ""
      and vim.bo[vim.api.nvim_win_get_buf(win)].buftype == ""
    then
      return win
    end
  end
end

local function restore_panel()
  if restoring_panel or hiding or not valid(panel) or vim.api.nvim_get_current_win() ~= panel then
    return
  end
  local current = Terminal.get(Terminal.current)
  local file = vim.api.nvim_win_get_buf(panel)
  if not current or file == current.buf then
    return
  end

  restoring_panel = true
  local target = editor_window(file)
  vim.api.nvim_win_set_buf(panel, current.buf)
  local moved = target and (vim.api.nvim_win_get_buf(target) == file or pcall(vim.api.nvim_win_set_buf, target, file))
  if not moved then
    vim.api.nvim_win_call(panel, function()
      vim.cmd("aboveleft split")
      target = vim.api.nvim_get_current_win()
      vim.api.nvim_win_set_buf(target, file)
    end)
  end
  editor = target
  vim.api.nvim_set_current_win(target)
  local restored_panel = panel
  local generation = focus_generation
  vim.schedule(function()
    if generation == focus_generation and panel == restored_panel and valid(target)
      and vim.api.nvim_get_current_win() == restored_panel
    then
      vim.api.nvim_set_current_win(target)
    end
  end)
  restoring_panel = false
end

create_sidebar = function()
  sidebar_buf = vim.api.nvim_create_buf(false, true)
  vim.bo[sidebar_buf].bufhidden = "wipe"
  vim.bo[sidebar_buf].buftype = "nofile"
  vim.bo[sidebar_buf].swapfile = false
  vim.bo[sidebar_buf].filetype = "terminaut"
  local side = Config.opts.sidebar.position == "left" and "leftabove" or "rightbelow"
  vim.cmd(side .. " " .. Config.opts.sidebar.width .. "vsplit")
  sidebar = vim.api.nvim_get_current_win()
  vim.api.nvim_win_set_buf(sidebar, sidebar_buf)
  clean_window(sidebar)
  setup_sidebar_highlight()
  vim.wo[sidebar].winbar = "%@v:lua.require'terminaut.ui'.focus_sidebar@%#Title# Terminals%*%=%X"
  vim.wo[sidebar].wrap = false
  vim.wo[sidebar].cursorline = true
  vim.wo[sidebar].cursorlineopt = "line"
  vim.wo[sidebar].winhighlight = "CursorLine:TerminautCursorLine"
  vim.wo[sidebar].winfixwidth = true
  Keys.setup_sidebar(sidebar_buf, sidebar, select_line)
end

watch_windows = function()
  local group = vim.api.nvim_create_augroup("terminaut_ui", { clear = true })
  vim.api.nvim_create_autocmd("ColorScheme", {
    group = group,
    callback = setup_sidebar_highlight,
  })
  local watched_panel = panel
  local windows = { tostring(panel) }
  if valid(sidebar) then
    windows[#windows + 1] = tostring(sidebar)
  end
  vim.api.nvim_create_autocmd("WinClosed", {
    group = group,
    pattern = windows,
    callback = function()
      if not hiding then
        vim.schedule(function()
          if panel == watched_panel then
            M.hide()
          end
        end)
      end
    end,
  })
  vim.api.nvim_create_autocmd("BufWinEnter", {
    group = group,
    nested = true,
    callback = restore_panel,
  })
end

function M.show()
  focus_generation = focus_generation + 1
  if not Terminal.current then
    local id, err = Terminal.create()
    if not id then
      return nil, err
    end
    return true
  end
  if not valid(panel) then
    M.hide()
    create_panel()
    watch_windows()
  end
  M.refresh()
  vim.api.nvim_set_current_win(panel)
  return true
end

function M.hide()
  focus_generation = focus_generation + 1
  vim.on_key(nil, mouse_click_ns)
  hiding = true
  close(sidebar)
  close(panel)
  sidebar, panel, sidebar_buf, editor = nil, nil, nil, nil
  hiding = false
  return true
end

function M.toggle()
  if valid(panel) then
    return M.hide()
  end
  return M.show()
end

return M
