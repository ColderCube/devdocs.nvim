local config = require("devdocs.config")
local path = require("devdocs.path")
local render = require("devdocs.render")
local store = require("devdocs.store")

local M = {}

local viewer_buf = nil
local states = {}

local function doc_title(doc)
  if doc.version and doc.version ~= "" then
    return string.format("%s %s", doc.name or doc.slug, doc.version)
  end
  return doc.name or doc.slug
end

local function format_winbar(entry)
  local sep = config.get().separator
  local parts = { doc_title(entry.doc) }
  if entry.type and entry.type ~= "" then
    table.insert(parts, entry.type)
  end
  table.insert(parts, entry.name or entry.path)
  local raw = table.concat(parts, sep)
  return (raw:gsub("%%", "%%%%"))
end

local function get_state(buf)
  buf = buf or (viewer_buf and vim.api.nvim_buf_is_valid(viewer_buf) and viewer_buf) or vim.api.nvim_get_current_buf()
  return states[buf], buf
end

function M.current_entry(buf)
  local state = get_state(buf)
  if not state then
    return nil
  end
  return state.stack[#state.stack]
end

local function map_keys(buf, lhs, rhs, desc)
  if not lhs then
    return
  end
  local keys = type(lhs) == "table" and lhs or { lhs }
  for _, k in ipairs(keys) do
    if type(k) == "string" and k ~= "" then
      vim.keymap.set("n", k, rhs, { buffer = buf, silent = true, nowait = true, desc = desc })
    end
  end
end

function M.apply_keymaps(buf)
  local km = config.get().keymaps
  if km == false or type(km) ~= "table" then
    return
  end
  map_keys(buf, km.follow_link, function() M.follow_link() end, "DevDocs: follow link")
  map_keys(buf, km.open_external, function() M.open_external() end, "DevDocs: open in browser")
  map_keys(buf, km.go_back, function() M.go_back() end, "DevDocs: history back")
  map_keys(buf, km.go_forward, function() M.go_forward() end, "DevDocs: history forward")
  map_keys(buf, km.next_link, function() M.next_link() end, "DevDocs: next link")
  map_keys(buf, km.prev_link, function() M.prev_link() end, "DevDocs: previous link")
  map_keys(buf, km.next_section, function() M.next_section() end, "DevDocs: next heading")
  map_keys(buf, km.prev_section, function() M.prev_section() end, "DevDocs: previous heading")
  map_keys(buf, km.next_entry, function() M.next_entry(vim.v.count1) end, "DevDocs: next entry")
  map_keys(buf, km.prev_entry, function() M.prev_entry(vim.v.count1) end, "DevDocs: previous entry")
  map_keys(buf, km.next_page, function() M.next_page(vim.v.count1) end, "DevDocs: next page")
  map_keys(buf, km.prev_page, function() M.prev_page(vim.v.count1) end, "DevDocs: previous page")
  map_keys(buf, km.first_page, function() M.first_page() end, "DevDocs: first page")
  map_keys(buf, km.last_page, function() M.last_page() end, "DevDocs: last page")
  map_keys(buf, km.outline, function() M.outline() end, "DevDocs: page outline")
  map_keys(buf, km.goto_target, function() M.goto_target() end, "DevDocs: jump to anchor target")
  map_keys(buf, km.copy_url, function() M.copy_url() end, "DevDocs: yank page URL")
  map_keys(buf, km.lookup, function() require("devdocs").lookup() end, "DevDocs: lookup entry")
  map_keys(buf, km.goto_page, function() M.goto_page() end, "DevDocs: jump to page")
  map_keys(buf, km.peruse, function() require("devdocs").peruse() end, "DevDocs: peruse document")
  map_keys(buf, km.close, function() M.close() end, "DevDocs: close window")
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
  M.apply_keymaps(viewer_buf)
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
  local state, b = get_state(buf)
  win = win or vim.fn.bufwinid(b)
  if win == -1 or not state then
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
  local max_row = vim.api.nvim_buf_line_count(b)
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

  vim.wo[win].winbar = format_winbar(entry)
  M.goto_target(win, buf)
  return buf, win
end

function M.go_back()
  local state = get_state()
  if not state or #state.stack < 2 then
    vim.notify("No previous entry", vim.log.levels.INFO)
    return
  end
  local cur = table.remove(state.stack)
  table.insert(state.forward_stack, cur)
  local prev = state.stack[#state.stack]
  M.render(prev, { no_push = true, keep_forward = true })
end

function M.go_forward()
  local state = get_state()
  if not state or #state.forward_stack == 0 then
    vim.notify("No next entry", vim.log.levels.INFO)
    return
  end
  local nxt = table.remove(state.forward_stack)
  M.render(nxt, { keep_forward = true })
end

function M.next_entry(count)
  count = count or 1
  local cur = M.current_entry()
  if not cur then
    return
  end
  local idx = store.read_index(cur.doc.slug)
  local entries = idx.entries or {}
  local pos = nil
  for i, it in ipairs(entries) do
    if it.path == cur.path then
      pos = i
      break
    end
  end
  if not pos then
    vim.notify("No current entry in index", vim.log.levels.WARN)
    return
  end
  local target = entries[pos + count]
  if not target then
    vim.notify(count < 0 and "No previous entry" or "No next entry", vim.log.levels.INFO)
    return
  end
  M.render({
    name = target.name,
    path = target.path,
    type = target.type,
    doc = cur.doc,
  })
end

function M.prev_entry(count)
  M.next_entry(-(count or 1))
end

function M.goto_page(doc, page)
  if not doc then
    local cur = M.current_entry()
    if not cur then
      return
    end
    doc = cur.doc
  end
  local idx = store.read_index(doc.slug)
  local pages = idx.pages or {}

  if page == nil then
    vim.ui.select(pages, { prompt = "Go to page:" }, function(choice)
      if choice then
        M.goto_page(doc, choice)
      end
    end)
    return
  end

  local page_path
  if type(page) == "number" then
    page_path = pages[page]
    if not page_path then
      vim.notify("Page out of range", vim.log.levels.INFO)
      return
    end
  else
    page_path = page
  end

  local entry = nil
  for _, it in ipairs(idx.entries or {}) do
    if it.path == page_path then
      entry = { name = it.name, path = it.path, type = it.type, doc = doc }
      break
    end
  end
  if not entry then
    entry = { name = page_path, path = page_path, doc = doc }
  end
  return M.render(entry)
end

function M.first_page()
  local cur = M.current_entry()
  if cur then
    M.goto_page(cur.doc, 1)
  end
end

function M.last_page()
  local cur = M.current_entry()
  if not cur then
    return
  end
  local pages = store.read_index(cur.doc.slug).pages or {}
  if #pages > 0 then
    M.goto_page(cur.doc, #pages)
  end
end

function M.next_page(count)
  count = count or 1
  local cur = M.current_entry()
  if not cur then
    return
  end
  local pages = store.read_index(cur.doc.slug).pages or {}
  local cur_file = path.file(cur.path)
  local pos = nil
  for i, p in ipairs(pages) do
    if p == cur_file then
      pos = i
      break
    end
  end
  if not pos then
    return
  end
  local dest = pos + count
  if dest < 1 or dest > #pages then
    vim.notify(count < 0 and "No previous page" or "No next page", vim.log.levels.INFO)
    return
  end
  M.goto_page(cur.doc, dest)
end

function M.prev_page(count)
  M.next_page(-(count or 1))
end

function M.next_section()
  local win = vim.api.nvim_get_current_win()
  local state = get_state(vim.api.nvim_win_get_buf(win))
  if not state or #state.headings == 0 then
    return
  end
  local row = vim.api.nvim_win_get_cursor(win)[1]
  for _, h in ipairs(state.headings) do
    if h.row > row then
      vim.api.nvim_win_set_cursor(win, { h.row, 0 })
      return
    end
  end
end

function M.prev_section()
  local win = vim.api.nvim_get_current_win()
  local state = get_state(vim.api.nvim_win_get_buf(win))
  if not state or #state.headings == 0 then
    return
  end
  local row = vim.api.nvim_win_get_cursor(win)[1]
  for i = #state.headings, 1, -1 do
    local h = state.headings[i]
    if h.row < row then
      vim.api.nvim_win_set_cursor(win, { h.row, 0 })
      return
    end
  end
end

function M.outline()
  local win = vim.api.nvim_get_current_win()
  local state = get_state(vim.api.nvim_win_get_buf(win))
  if not state or #state.headings == 0 then
    vim.notify("No headings on this page", vim.log.levels.INFO)
    return
  end
  vim.ui.select(state.headings, {
    prompt = "Page outline:",
    format_item = function(h)
      return string.rep("  ", math.max(0, (h.level or 1) - 1)) .. h.text
    end,
  }, function(choice)
    if choice and vim.api.nvim_win_is_valid(win) then
      vim.api.nvim_win_set_cursor(win, { choice.row, 0 })
    end
  end)
end

function M.copy_url()
  local win = vim.api.nvim_get_current_win()
  local buf = vim.api.nvim_win_get_buf(win)
  local state = get_state(buf)
  local cur = state and state.stack[#state.stack]
  if not cur then
    return
  end

  local url
  local link = find_link_at_cursor(win, state)
  if link then
    if path.is_internal(link.href) then
      local dest = path.expand(link.href, cur.path)
      url = string.format("%s/%s/%s", config.get().site_url, cur.doc.slug, dest)
    else
      url = link.href
    end
  else
    url = path.entry_url(config.get().site_url, cur)
  end

  vim.fn.setreg('"', url)
  pcall(vim.fn.setreg, "+", url)
  vim.notify("Copied " .. url, vim.log.levels.INFO)
  return url
end

function M.close()
  local win = vim.api.nvim_get_current_win()
  if #vim.api.nvim_tabpage_list_wins(0) > 1 then
    vim.api.nvim_win_close(win, true)
  else
    vim.cmd("bdelete")
  end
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
  local state = get_state(buf)
  return state
end

return M
