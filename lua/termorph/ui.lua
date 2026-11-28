local Config = require("termorph.config")
local Terminal = require("termorph.terminal")
local Keys = require("termorph.keys")

local M = {}
local panel, sidebar, sidebar_buf
local hiding = false
local create_sidebar, watch_windows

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

local function select_line()
  local entry = Terminal.list()[vim.api.nvim_win_get_cursor(sidebar)[1]]
  if entry then
    Terminal.select(entry.id)
  end
end

--- Create a terminal when the winbar's plus button is clicked.
---@param _ integer
---@param _ integer
---@param button string
function M.new_terminal(_, _, button)
  if button ~= "l" then
    return
  end
  vim.schedule(function()
    local id, err = Terminal.create()
    if not id then
      vim.notify(err, vim.log.levels.ERROR, { title = "Termorph" })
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
      .. "  %@v:lua.require'termorph.ui'.new_terminal@%X%* "
    return
  end
  vim.wo[panel].winbar = ""
  if not valid(sidebar) then
    vim.api.nvim_win_call(panel, create_sidebar)
    watch_windows()
  end
  local lines, selected = {}, 1
  for i, terminal in ipairs(terminals) do
    lines[i] = (terminal.id == Terminal.current and "▸ " or "  ")
      .. terminal.name .. (terminal.exited and " [exited]" or "")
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
  vim.cmd("botright " .. Config.opts.height .. "split")
  panel = vim.api.nvim_get_current_win()
  vim.api.nvim_win_set_buf(panel, Terminal.get(Terminal.current).buf)
  clean_window(panel)
  vim.wo[panel].list = false
end

create_sidebar = function()
  sidebar_buf = vim.api.nvim_create_buf(false, true)
  vim.bo[sidebar_buf].bufhidden = "wipe"
  vim.bo[sidebar_buf].buftype = "nofile"
  vim.bo[sidebar_buf].swapfile = false
  vim.bo[sidebar_buf].filetype = "termorph"
  local side = Config.opts.sidebar.position == "left" and "leftabove" or "rightbelow"
  vim.cmd(side .. " " .. Config.opts.sidebar.width .. "vsplit")
  sidebar = vim.api.nvim_get_current_win()
  vim.api.nvim_win_set_buf(sidebar, sidebar_buf)
  clean_window(sidebar)
  vim.wo[sidebar].wrap = false
  vim.wo[sidebar].winfixwidth = true
  Keys.setup_sidebar(sidebar_buf, sidebar, select_line)
end

watch_windows = function()
  local group = vim.api.nvim_create_augroup("termorph_ui", { clear = true })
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
end

function M.show()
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
  hiding = true
  close(sidebar)
  close(panel)
  sidebar, panel, sidebar_buf = nil, nil, nil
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
