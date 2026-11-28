local M = {}

function M.cleanup()
  local term = require("terminaut")
  term.hide()
  for _, terminal in ipairs(term.list()) do
    term.close(terminal.id)
  end
end

function M.sidebar()
  for _, win in ipairs(vim.api.nvim_list_wins()) do
    if vim.bo[vim.api.nvim_win_get_buf(win)].filetype == "terminaut" then
      return win
    end
  end
end

function M.mapping(buf, mode, lhs)
  for _, mapping in ipairs(vim.api.nvim_buf_get_keymap(buf, mode)) do
    if mapping.lhs:lower() == lhs:lower() then
      return mapping.callback
    end
  end
end

return M
