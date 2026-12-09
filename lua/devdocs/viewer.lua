local store = require("devdocs.store")

local M = {}

local viewer_buf = nil

local function decode_entities(str)
  local entities = {
    lt = "<",
    gt = ">",
    amp = "&",
    quot = '"',
    apos = "'",
    nbsp = " ",
  }
  return (str:gsub("&([%a%d#]+);", function(ent)
    if entities[ent] then
      return entities[ent]
    end
    return "&" .. ent .. ";"
  end))
end

-- v0.1 rough HTML-to-plain-text renderer (will be replaced by full DOM layout engine in Slice 3).
local function strip_html(html)
  local s = html
  s = s:gsub("<[Ss][Cc][Rr][Ii][Pp][Tt][^>]*>.-</[Ss][Cc][Rr][Ii][Pp][Tt]>", "")
  s = s:gsub("<[Ss][Tt][Yy][Ll][Ee][^>]*>.-</[Ss][Tt][Yy][Ll][Ee]>", "")
  s = s:gsub("</?[pPhH1-6divlrtb][^>]*>", "\n")
  s = s:gsub("<[^>]+>", "")
  s = decode_entities(s)
  local lines = {}
  for line in (s .. "\n"):gmatch("(.-)\n") do
    local trimmed = vim.trim(line)
    if trimmed ~= "" then
      table.insert(lines, trimmed)
    end
  end
  if #lines == 0 then
    lines = { "" }
  end
  return lines
end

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
  local lines = strip_html(html)
  local buf = ensure_buffer()

  vim.bo[buf].modifiable = true
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  vim.bo[buf].modifiable = false

  -- Ensure visible in a window
  local win = vim.fn.bufwinid(buf)
  if win == -1 then
    vim.cmd("split")
    win = vim.api.nvim_get_current_win()
    vim.api.nvim_win_set_buf(win, buf)
  end

  return buf, win
end

return M
