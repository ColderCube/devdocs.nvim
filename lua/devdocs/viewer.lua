local config = require("devdocs.config")
local path = require("devdocs.path")
local render = require("devdocs.render")
local store = require("devdocs.store")

local M = {}

local viewer_buf = nil
local states = {}

local function get_state(buf)
  buf = buf or vim.api.nvim_get_current_buf()
  return states[buf]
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
  states[viewer_buf] = {
    stack = {},
    forward_stack = {},
    links = {},
    targets = {},
    headings = {},
  }
  return viewer_buf
end

local function find_link_at_cursor(win, state)
  if not state or not state.links or #state.links == 0 then
    return nil
  end
  local pos = vim.api.nvim_win_get_cursor(win)
  local row0 = pos[1] - 1
  local col0 = pos[2]
  for _, link in ipairs(state.links) do
    if link.row == row0 and col0 >= link.col and col0 < link.end_col then
      return link
    end
  end
  return nil
end

function M.goto_target(win, buf)
  buf = buf or (viewer_buf and vim.api.nvim_buf_is_valid(viewer_buf) and viewer_buf) or vim.api.nvim_get_current_buf()
  win = win or vim.fn.bufwinid(buf)
  if win == -1 then
    return
  end
  local state = get_state(buf)
  if not state then
    return
  end
  local entry = state.stack[#state.stack]
  if not entry then
    return
  end
  local frag = entry.fragment or path.fragment(entry.path)
  local target_row = 1
  if frag then
    local decoded = path.hex_decode(frag)
    target_row = state.targets[decoded] or state.targets[frag] or 1
  end
  local max_row = vim.api.nvim_buf_line_count(buf)
  target_row = math.max(1, math.min(target_row, max_row))
  vim.api.nvim_win_set_cursor(win, { target_row, 0 })
end

function M.render(entry, opts)
  opts = opts or {}
  local html = store.read_page(entry.doc.slug, entry.path)
  local buf = ensure_buffer()
  local state = states[buf]

  local win = vim.fn.bufwinid(buf)
  if win == -1 then
    vim.cmd("split")
    win = vim.api.nvim_get_current_win()
    vim.api.nvim_win_set_buf(win, buf)
  end

  local width = math.min(100, math.max(40, vim.api.nvim_win_get_width(win) - 2))
  local result = render.render_html_to_buf(buf, html, {
    width = width,
    doc = entry.doc,
    fontify_code_blocks = config.get().fontify_code_blocks,
  })

  state.links = result.links or {}
  state.targets = result.targets or {}
  state.headings = result.headings or {}

  if not opts.no_push then
    table.insert(state.stack, entry)
    if not opts.keep_forward then
      state.forward_stack = {}
    end
  end

  M.goto_target(win, buf)
  return buf, win
end

function M.follow_link()
  local win = vim.api.nvim_get_current_win()
  local buf = vim.api.nvim_win_get_buf(win)
  local state = get_state(buf)
  local link = find_link_at_cursor(win, state)
  if not link then
    return
  end

  local href = link.href
  if not path.is_internal(href) then
    vim.ui.open(href)
    return
  end

  local cur = state.stack[#state.stack]
  if not cur then
    return
  end

  local dest = path.expand(href, cur.path)
  local dest_file = path.file(dest)
  local dest_frag = path.fragment(dest)

  -- Look up matching entry in the doc's index
  local idx = store.read_index(cur.doc.slug)
  local matched = nil
  for _, it in ipairs(idx.entries or {}) do
    if it.path == dest or it.path == dest_file then
      matched = {
        name = it.name,
        path = it.path,
        type = it.type,
        doc = cur.doc,
        fragment = dest_frag,
      }
      break
    end
  end

  if not matched then
    matched = {
      name = dest,
      path = dest_file,
      doc = cur.doc,
      fragment = dest_frag,
    }
  end

  M.render(matched)
end

function M.open_external()
  local win = vim.api.nvim_get_current_win()
  local buf = vim.api.nvim_win_get_buf(win)
  local state = get_state(buf)
  local link = find_link_at_cursor(win, state)
  if link then
    if path.is_internal(link.href) and state and state.stack[#state.stack] then
      local cur = state.stack[#state.stack]
      local dest = path.expand(link.href, cur.path)
      vim.ui.open(string.format("%s/%s/%s", config.get().site_url, cur.doc.slug, dest))
    else
      vim.ui.open(link.href)
    end
    return
  end

  local cur = state and state.stack[#state.stack]
  if cur then
    vim.ui.open(path.entry_url(config.get().site_url, cur))
  end
end

local function jump_link(dir)
  local win = vim.api.nvim_get_current_win()
  local buf = vim.api.nvim_win_get_buf(win)
  local state = get_state(buf)
  if not state or not state.links or #state.links == 0 then
    return
  end

  local pos = vim.api.nvim_win_get_cursor(win)
  local row0, col0 = pos[1] - 1, pos[2]

  if dir > 0 then
    for _, link in ipairs(state.links) do
      if link.row > row0 or (link.row == row0 and link.col > col0) then
        vim.api.nvim_win_set_cursor(win, { link.row + 1, link.col })
        return
      end
    end
    local first = state.links[1]
    vim.api.nvim_win_set_cursor(win, { first.row + 1, first.col })
  else
    for i = #state.links, 1, -1 do
      local link = state.links[i]
      if link.row < row0 or (link.row == row0 and link.col < col0) then
        vim.api.nvim_win_set_cursor(win, { link.row + 1, link.col })
        return
      end
    end
    local last = state.links[#state.links]
    vim.api.nvim_win_set_cursor(win, { last.row + 1, last.col })
  end
end

function M.next_link()
  jump_link(1)
end

function M.prev_link()
  jump_link(-1)
end

function M.get_state(buf)
  return get_state(buf)
end

return M
