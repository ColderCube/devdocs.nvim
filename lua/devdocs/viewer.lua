local store = require("devdocs.store")
local render = require("devdocs.render")

local M = {}

local viewer_buf = nil

local function ensure_buffer()
  if viewer_buf and vim.api.nvim_buf_is_valid(viewer_buf) then
    return viewer_buf
  end
  viewer_buf = vim.api.nvim_create_buf(false, true)
  pcall(vim.api.nvim_buf_set_name, viewer_buf, "*devdocs*")
  vim.bo[viewer_buf].buftype = "nofile"
  vim.bo[viewer_buf].bufhidden = "hide"
  vim.bo[viewer_buf].swapfile = false
  vim.bo[viewer_buf].filetype = "devdocs"
  vim.bo[viewer_buf].modifiable = false
  return viewer_buf
end

function M.render(entry)
  local html = store.read_page(entry.doc.slug, entry.path)
  local buf = ensure_buffer()

  -- Ensure visible in a window so we can measure width
  local win = vim.fn.bufwinid(buf)
  if win == -1 then
    vim.cmd("split")
    win = vim.api.nvim_get_current_win()
    vim.api.nvim_win_set_buf(win, buf)
  end

  local width = math.min(100, math.max(40, vim.api.nvim_win_get_width(win) - 2))
  render.render_html_to_buf(buf, html, { width = width, doc = entry.doc })

  return buf, win
end

return M
