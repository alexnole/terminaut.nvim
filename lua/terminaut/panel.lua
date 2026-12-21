local Config = require("terminaut.config")
local Terminal = require("terminaut.terminals")
local M = {}
local panel, sidebar, sidebar_buf, editor
local float_zindex = 10
local hiding = false
local restoring_panel = false
local focus_generation = 0
local create_sidebar, watch_windows
local ui_group
local mouse_click_ns = vim.api.nvim_create_namespace("terminaut_mouse_click")

local function valid(win)
  return win and vim.api.nvim_win_is_valid(win)
end

local function close(win)
  if valid(win) then
    pcall(vim.api.nvim_win_close, win, true)
  end
end

local function float_size(value, available)
  local size = value < 1 and math.floor(available * value) or value
  return math.max(1, math.min(size, available))
end

local function float_borders(sidebar_position)
  local shapes = {
    none = { "", "", "", "", "", "", "", "" },
    single = { "┌", "─", "┐", "│", "┘", "─", "└", "│" },
    double = { "╔", "═", "╗", "║", "╝", "═", "╚", "║" },
    rounded = { "╭", "─", "╮", "│", "╯", "─", "╰", "│" },
    solid = { "┌", "─", "┐", "│", "┘", "─", "└", "│" },
    shadow = { "╭", "─", "╮", "│", "╯", "─", "╰", "│" },
  }
  local sidebar_border = vim.deepcopy(shapes[Config.opts.float.border])
  local panel_border = vim.deepcopy(sidebar_border)
  local junction_top, junction_bottom = "┬", "┴"
  if Config.opts.float.border == "double" then
    junction_top, junction_bottom = "╦", "╩"
  elseif Config.opts.float.border == "none" then
    junction_top, junction_bottom = "", ""
  end

  -- Draw one split-like separator and keep the rounded frame only on the outside.
  if sidebar_position == "right" then
    panel_border[3], panel_border[5] = junction_top, junction_bottom
    panel_border[4] = { panel_border[4], "FloatBorder" }
    sidebar_border[1], sidebar_border[7] = junction_top, junction_bottom
    sidebar_border[8] = { sidebar_border[8], "FloatBorder" }
  else
    sidebar_border[3], sidebar_border[5] = junction_top, junction_bottom
    sidebar_border[4] = { sidebar_border[4], "FloatBorder" }
    panel_border[1], panel_border[7] = junction_top, junction_bottom
    panel_border[8] = { panel_border[8], "FloatBorder" }
  end
  return sidebar_border, panel_border
end

local function position_floats()
  if Config.opts.layout ~= "float" or not valid(panel) then
    return
  end
  local columns, lines = vim.o.columns, vim.o.lines - vim.o.cmdheight
  local available_width, available_height = math.max(1, columns - 4), math.max(1, lines - 4)
  local height = float_size(Config.opts.float.height, available_height)
  local total_width = float_size(Config.opts.float.width, available_width)
  local sidebar_width = valid(sidebar) and math.min(Config.opts.sidebar.width, math.max(1, total_width - 1)) or 0
  local has_sidebar = sidebar_width > 0
  local separator = has_sidebar and 1 or 0
  local terminal_width = math.max(1, total_width - sidebar_width - separator)
  local col = math.max(0, math.floor((columns - total_width) / 2))
  local row = math.max(0, math.floor((lines - height) / 2))
  local sidebar_position = Config.opts.sidebar.position
  local panel_col = sidebar_position == "left" and col + sidebar_width + separator or col
  local sidebar_col = sidebar_position == "left" and col or col + total_width - sidebar_width
  local sidebar_border, panel_border = float_borders(sidebar_position)
  pcall(vim.api.nvim_win_set_config, panel, {
    relative = "editor",
    row = row,
    col = panel_col,
    width = terminal_width,
    height = height,
    style = "minimal",
    border = has_sidebar and panel_border or Config.opts.float.border,
    zindex = float_zindex,
  })
  if valid(sidebar) then
    pcall(vim.api.nvim_win_set_config, sidebar, {
      relative = "editor",
      row = row,
      col = sidebar_col,
      width = sidebar_width,
      height = height,
      style = "minimal",
      border = sidebar_border,
      zindex = float_zindex,
    })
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
  local group = vim.api.nvim_get_hl(0, { name = "CursorLine", link = false }).bg and "CursorLine" or "PmenuSel"
  local existing = vim.api.nvim_get_hl(0, { name = "TerminautCursorLine", link = true })
  if not next(existing) or existing.link == "CursorLine" or existing.link == "PmenuSel" then
    vim.api.nvim_set_hl(0, "TerminautCursorLine", { link = group })
  end
end

---@param terminal_id fun(): integer?
local function enter_after_mouse_release(terminal_id, initial)
  local clicked_panel = panel
  vim.on_key(function(_, typed)
    if not vim.fn.keytrans(typed or ""):match("^<%d*%-?LeftRelease>$") then
      return
    end
    vim.on_key(nil, mouse_click_ns)
    vim.schedule(function()
      local id = terminal_id()
      local terminal = id and Terminal.get(id)
      local enabled
      if id then
        if initial then
          enabled = terminal and terminal.options.start_insert
        else
          enabled = terminal and terminal.options.auto_insert
        end
      end
      if
        terminal
        and enabled
        and not terminal.exited
        and valid(clicked_panel)
        and panel == clicked_panel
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

---@param buf integer
---@param win integer
---@param select_sidebar_line fun(mouse?: boolean)
local function setup_sidebar_keys(buf, win, select_sidebar_line)
  local function current_terminal()
    local entry = Terminal.list()[vim.api.nvim_win_get_cursor(win)[1]]
    return entry and Terminal.get(entry.id)
  end
  vim.keymap.set("n", "a", function()
    M.new_terminal(0, 0, "l")
  end, { buffer = buf, silent = true, desc = "Create default terminal" })
  vim.keymap.set("n", "A", function()
    M.new_terminal(0, 0, "r")
  end, { buffer = buf, silent = true, desc = "Pick terminal shell" })
  vim.keymap.set("n", "r", function()
    local terminal = current_terminal()
    if not terminal then
      return
    end
    vim.ui.input({ prompt = "Rename terminal: ", default = terminal.name }, function(name)
      if name == nil then
        return
      end
      local ok, err = terminal:rename(name)
      if not ok then
        vim.notify(err or "Failed to rename terminal", vim.log.levels.ERROR, { title = "Terminaut" })
      end
    end)
  end, { buffer = buf, silent = true, desc = "Rename terminal" })
  vim.keymap.set("n", "d", function()
    local terminal = current_terminal()
    if not terminal then
      return
    end
    local function close_terminal()
      if Terminal.get(terminal.id) then
        terminal:close()
      end
    end
    terminal:has_child_process(function(has_child_process)
      if not Terminal.get(terminal.id) then
        return
      end
      if has_child_process == false then
        close_terminal()
        return
      end
      vim.ui.select({ "Yes", "No" }, {
        prompt = has_child_process and ("Close %s? A process is still running"):format(terminal.name)
          or ("Could not check for running processes in %s. Close it anyway?"):format(terminal.name),
      }, function(choice)
        if choice == "Yes" then
          close_terminal()
        end
      end)
    end)
  end, { buffer = buf, silent = true, desc = "Delete terminal" })
  vim.keymap.set("n", "<CR>", select_sidebar_line, { buffer = buf, silent = true, desc = "Select terminal" })
  vim.keymap.set("n", "q", M.hide, { buffer = buf, silent = true, desc = "Hide the terminal panel" })
  vim.keymap.set("n", "<LeftMouse>", function()
    local mouse = vim.fn.getmousepos()
    if mouse.winid ~= win or mouse.line < 1 then
      vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes("<LeftMouse>", true, false, true), "n", false)
      return
    end
    vim.api.nvim_win_set_cursor(win, { mouse.line, 0 })
  end, { buffer = buf, silent = true, desc = "Select sidebar row" })
  vim.keymap.set("n", "<2-LeftMouse>", function()
    local mouse = vim.fn.getmousepos()
    if mouse.winid ~= win or mouse.line < 1 then
      vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes("<2-LeftMouse>", true, false, true), "n", false)
      return
    end
    vim.api.nvim_win_set_cursor(win, { mouse.line, 0 })
    select_sidebar_line(true)
  end, { buffer = buf, silent = true, desc = "Open terminal" })
  for _, direction in ipairs({ "h", "l" }) do
    local dir = direction
    local mapping = Config.opts.keys["nav_" .. dir]
    local mode = mapping and mapping.mode
    if mapping and (mode == nil or mode == "n" or (type(mode) == "table" and vim.tbl_contains(mode, "n"))) then
      vim.keymap.set("n", mapping[1], function()
        vim.schedule(function()
          if not M.navigate(dir) then
            vim.cmd.wincmd(dir)
          end
        end)
      end, { buffer = buf, silent = true, desc = dir == "h" and "Focus terminal sidebar" or "Focus terminal" })
    end
  end
end

local function select_line(mouse)
  local entry = Terminal.list()[vim.api.nvim_win_get_cursor(sidebar)[1]]
  if entry then
    if mouse then
      enter_after_mouse_release(function()
        return entry.id
      end)
    end
    local terminal = Terminal.get(entry.id)
    if terminal then
      terminal:select()
    end
  end
end

---@param button string
function M.new_terminal(_, _, button)
  if button == "r" then
    vim.schedule(function()
      require("terminaut.profiles").shell_profiles(function(profiles)
        if #profiles == 0 then
          vim.notify("No shell profiles available", vim.log.levels.WARN, { title = "Terminaut" })
          return
        end
        vim.ui.select(profiles, {
          prompt = "Select shell",
          format_item = function(profile)
            return profile.name
          end,
        }, function(profile)
          if not profile then
            return
          end
          local id, err = Terminal.create(profile.cmd, { name = profile.name, env = profile.env, icon = profile.icon })
          if not id then
            vim.notify(err or "Failed to create terminal", vim.log.levels.ERROR, { title = "Terminaut" })
          end
        end)
      end)
    end)
    return
  end
  if button ~= "l" then
    return
  end
  local created
  enter_after_mouse_release(function()
    return created
  end, true)
  vim.schedule(function()
    local id, err = Terminal.create()
    created = id
    if not id then
      vim.on_key(nil, mouse_click_ns)
      vim.notify(err or "Failed to create terminal", vim.log.levels.ERROR, { title = "Terminaut" })
    end
  end)
end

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
      position_floats()
      watch_windows()
    end
    local name = current.name:gsub("%%", "%%%%")
    local icon = (current.icon or ""):gsub("%%", "%%%%")
    vim.wo[panel].winbar = "%=%#Title#"
      .. icon
      .. " "
      .. name
      .. "  %@v:lua.require'terminaut.panel'.new_terminal@%X%* "
    return
  end
  vim.wo[panel].winbar = ""
  if not valid(sidebar) then
    vim.api.nvim_win_call(panel, create_sidebar)
    watch_windows()
  end
  position_floats()
  local lines, selected = {}, 1
  for i, terminal in ipairs(terminals) do
    lines[i] = " " .. (terminal.icon or "") .. " " .. terminal.name .. (terminal.exited and " [exited]" or "")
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
  if Config.opts.layout == "float" then
    panel = vim.api.nvim_open_win(Terminal.get(Terminal.current).buf, true, {
      relative = "editor",
      row = 0,
      col = 0,
      width = float_size(Config.opts.float.width, math.max(1, vim.o.columns - 4)),
      height = float_size(Config.opts.float.height, math.max(1, vim.o.lines - vim.o.cmdheight - 4)),
      style = "minimal",
      border = Config.opts.float.border,
      zindex = float_zindex,
    })
    position_floats()
  else
    vim.cmd("botright " .. Config.opts.height .. "split")
    panel = vim.api.nvim_get_current_win()
    vim.api.nvim_win_set_buf(panel, Terminal.get(Terminal.current).buf)
  end
  clean_window(panel)
  vim.wo[panel].list = false
end

local function editor_window(file)
  local windows = vim.api.nvim_tabpage_list_wins(0)
  for _, win in ipairs(windows) do
    if
      win ~= panel
      and win ~= sidebar
      and vim.api.nvim_win_get_config(win).relative == ""
      and vim.api.nvim_win_get_buf(win) == file
    then
      return win
    end
  end
  if
    valid(editor)
    and vim.api.nvim_win_get_tabpage(editor) == vim.api.nvim_get_current_tabpage()
    and vim.api.nvim_win_get_config(editor).relative == ""
    and vim.bo[vim.api.nvim_win_get_buf(editor)].buftype == ""
  then
    return editor
  end
  for _, win in ipairs(windows) do
    if
      win ~= panel
      and win ~= sidebar
      and vim.api.nvim_win_get_config(win).relative == ""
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
    if
      generation == focus_generation
      and panel == restored_panel
      and valid(target)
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
  if Config.opts.layout == "float" then
    sidebar = vim.api.nvim_open_win(sidebar_buf, false, {
      relative = "editor",
      row = 0,
      col = 0,
      width = Config.opts.sidebar.width,
      height = float_size(Config.opts.float.height, math.max(1, vim.o.lines - vim.o.cmdheight - 4)),
      style = "minimal",
      border = Config.opts.float.border,
      zindex = float_zindex,
    })
    position_floats()
  else
    local side = Config.opts.sidebar.position == "left" and "leftabove" or "rightbelow"
    vim.cmd(side .. " " .. Config.opts.sidebar.width .. "vsplit")
    sidebar = vim.api.nvim_get_current_win()
  end
  vim.api.nvim_win_set_buf(sidebar, sidebar_buf)
  clean_window(sidebar)
  setup_sidebar_highlight()
  vim.wo[sidebar].winbar = "%@v:lua.require'terminaut.panel'.focus_sidebar@%#Title# Terminals%*%=%X"
  vim.wo[sidebar].wrap = false
  vim.wo[sidebar].cursorline = true
  vim.wo[sidebar].cursorlineopt = "line"
  vim.wo[sidebar].winhighlight = "CursorLine:TerminautCursorLine"
  vim.wo[sidebar].winfixwidth = true
  setup_sidebar_keys(sidebar_buf, sidebar, select_line)
end

watch_windows = function()
  if ui_group then
    vim.api.nvim_del_augroup_by_id(ui_group)
  end
  ui_group = vim.api.nvim_create_augroup("terminaut_ui", { clear = true })
  local group = ui_group
  vim.api.nvim_create_autocmd("ColorScheme", {
    group = group,
    callback = setup_sidebar_highlight,
  })
  vim.api.nvim_create_autocmd("VimResized", {
    group = group,
    callback = position_floats,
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
  vim.api.nvim_create_autocmd("WinEnter", {
    group = group,
    callback = function()
      if vim.api.nvim_get_current_win() == panel then
        return
      end
      local active_panel = panel
      vim.schedule(function()
        if not valid(active_panel) or vim.api.nvim_get_current_win() == active_panel then
          return
        end
        local cursor = vim.api.nvim_win_get_cursor(active_panel)
        vim.api.nvim_win_set_cursor(active_panel, cursor)
        pcall(vim.api.nvim__redraw, { win = active_panel, valid = false, flush = true })
      end)
    end,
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

function M.is_visible()
  return valid(panel)
end

function M.is_focused()
  return valid(panel) and vim.api.nvim_get_current_win() == panel
end

function M.navigate(direction)
  local current = vim.api.nvim_get_current_win()
  local side = Config.opts.sidebar.position
  if current == panel and valid(sidebar) and direction == (side == "left" and "h" or "l") then
    vim.api.nvim_set_current_win(sidebar)
    return true
  end
  if current == sidebar and valid(panel) and direction == (side == "left" and "l" or "h") then
    vim.api.nvim_set_current_win(panel)
    return true
  end
  return false
end

function M.set_layout(layout)
  if layout ~= "horizontal" and layout ~= "float" then
    return nil, "layout must be horizontal or float"
  end
  if Config.opts.layout == layout then
    return true
  end
  local visible = M.is_visible()
  local focused = visible and M.is_focused()
  local return_to = visible and not focused and vim.api.nvim_get_current_win() or nil
  local previous = Config.opts.layout
  Config.opts.layout = layout
  if visible then
    M.hide()
    local ok, err = M.show()
    if not ok then
      Config.opts.layout = previous
      return nil, err
    end
    if return_to and valid(return_to) then
      vim.api.nvim_set_current_win(return_to)
    end
  end
  return true
end

function M.set_sidebar_position(position)
  if position ~= "left" and position ~= "right" then
    return nil, "sidebar position must be left or right"
  end
  if Config.opts.sidebar.position == position then
    return true
  end
  local visible = M.is_visible()
  local focused = visible and M.is_focused()
  local return_to = visible and not focused and vim.api.nvim_get_current_win() or nil
  local previous = Config.opts.sidebar.position
  Config.opts.sidebar.position = position
  if visible then
    M.hide()
    local ok, err = M.show()
    if not ok then
      Config.opts.sidebar.position = previous
      return nil, err
    end
    if return_to and valid(return_to) then
      vim.api.nvim_set_current_win(return_to)
    end
  end
  return true
end

function M.hide()
  focus_generation = focus_generation + 1
  vim.on_key(nil, mouse_click_ns)
  hiding = true
  close(sidebar)
  close(panel)
  sidebar, panel, sidebar_buf, editor = nil, nil, nil, nil
  if ui_group then
    vim.api.nvim_del_augroup_by_id(ui_group)
    ui_group = nil
  end
  hiding = false
  return true
end

return M
