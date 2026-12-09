local M = {}

local SUPPRESSED_TAGS = {
  script = true,
  style = true,
  noscript = true,
  head = true,
  template = true,
}

local HEADING_HL = {
  h1 = "@markup.heading.1",
  h2 = "@markup.heading.2",
  h3 = "@markup.heading.3",
  h4 = "@markup.heading.4",
  h5 = "@markup.heading.5",
  h6 = "@markup.heading.6",
}

local INLINE_HL = {
  strong = "@markup.strong",
  b = "@markup.strong",
  em = "@markup.italic",
  i = "@markup.italic",
  code = "@markup.raw",
  kbd = "@markup.raw",
  var = "@markup.raw",
  samp = "@markup.raw",
  del = "@markup.strikethrough",
  s = "@markup.strikethrough",
}

local BLOCK_TAGS = {
  div = true,
  section = true,
  article = true,
  main = true,
  header = true,
  footer = true,
  nav = true,
  aside = true,
  figure = true,
  figcaption = true,
  p = true,
  h1 = true,
  h2 = true,
  h3 = true,
  h4 = true,
  h5 = true,
  h6 = true,
  ul = true,
  ol = true,
  li = true,
  blockquote = true,
  pre = true,
  hr = true,
  table = true,
  dl = true,
  dt = true,
  dd = true,
}

local function new_ctx(opts)
  opts = opts or {}
  return {
    lines = {},
    highlights = {},
    links = {},
    targets = {},
    headings = {},
    code_blocks = {},
    width = opts.width or 80,
    indent = 0,
    quote_depth = 0,
    list_stack = {},
    active_hls = {},
    active_href = nil,
    cur_line = "",
    cur_started = false,
    pending_space = false,
    need_blank_line = false,
  }
end

local function line_prefix(ctx)
  local parts = {}
  if ctx.quote_depth > 0 then
    table.insert(parts, string.rep("│ ", ctx.quote_depth))
  end
  if ctx.indent > 0 then
    table.insert(parts, string.rep(" ", ctx.indent))
  end
  return table.concat(parts)
end

local function ensure_line_started(ctx, custom_prefix)
  if not ctx.cur_started then
    if ctx.need_blank_line and #ctx.lines > 0 and ctx.lines[#ctx.lines] ~= "" then
      table.insert(ctx.lines, "")
    end
    ctx.need_blank_line = false
    local prefix = custom_prefix or line_prefix(ctx)
    ctx.cur_line = prefix
    ctx.cur_started = true
    ctx.pending_space = false
    if ctx.quote_depth > 0 and #prefix > 0 then
      table.insert(ctx.highlights, {
        row = #ctx.lines,
        col = 0,
        end_col = #prefix,
        hl_group = "@markup.quote",
        priority = 90,
      })
    end
  end
end

local function flush_line(ctx)
  if ctx.cur_started then
    local row = #ctx.lines
    local line = ctx.cur_line
    -- Trim trailing spaces only if they don't invalidate extmarks; clamp extmarks safely
    local trimmed = line:gsub("%s+$", "")
    local tlen = #trimmed
    for _, h in ipairs(ctx.highlights) do
      if h.row == row then
        if h.end_col > tlen then
          h.end_col = tlen
        end
        if h.col > tlen then
          h.col = tlen
        end
      end
    end
    for _, l in ipairs(ctx.links) do
      if l.row == row and l.end_col > tlen then
        l.end_col = tlen
      end
    end
    table.insert(ctx.lines, trimmed)
    ctx.cur_line = ""
    ctx.cur_started = false
    ctx.pending_space = false
  end
end

local function emit_word(ctx, word)
  ensure_line_started(ctx)
  local prefix = line_prefix(ctx)
  local cur_w = vim.fn.strdisplaywidth(ctx.cur_line)
  local word_w = vim.fn.strdisplaywidth(word)
  local space_w = (ctx.pending_space and #ctx.cur_line > #prefix) and 1 or 0

  if #ctx.cur_line > #prefix and (cur_w + space_w + word_w > ctx.width) then
    flush_line(ctx)
    ensure_line_started(ctx)
    space_w = 0
  end

  if space_w == 1 then
    ctx.cur_line = ctx.cur_line .. " "
  end
  ctx.pending_space = false

  local row = #ctx.lines
  local start_col = #ctx.cur_line
  ctx.cur_line = ctx.cur_line .. word
  local end_col = #ctx.cur_line

  for _, hl in ipairs(ctx.active_hls) do
    local prev = ctx.highlights[#ctx.highlights]
    if prev and prev.row == row and prev.hl_group == hl and prev.end_col >= start_col - 1 and prev.end_col <= start_col then
      prev.end_col = end_col
    else
      table.insert(ctx.highlights, {
        row = row,
        col = start_col,
        end_col = end_col,
        hl_group = hl,
        priority = 100,
      })
    end
  end

  if ctx.active_href then
    local prev = ctx.links[#ctx.links]
    if prev and prev.row == row and prev.href == ctx.active_href and prev.end_col >= start_col - 1 and prev.end_col <= start_col then
      prev.end_col = end_col
    else
      table.insert(ctx.links, {
        row = row,
        col = start_col,
        end_col = end_col,
        href = ctx.active_href,
      })
    end
  end
end

local function emit_inline_text(ctx, text)
  if not text or text == "" then
    return
  end
  local collapsed = text:gsub("[%s]+", " ")
  local starts_space = collapsed:sub(1, 1) == " "
  local ends_space = collapsed:sub(-1) == " "

  if starts_space and ctx.cur_started then
    ctx.pending_space = true
  end

  for word in collapsed:gmatch("%S+") do
    emit_word(ctx, word)
    ctx.pending_space = true
  end

  if not ends_space then
    ctx.pending_space = false
  end
end

local function record_target(ctx, node)
  local id = node.attrs and (node.attrs.id or node.attrs.name)
  if id and id ~= "" then
    local row = #ctx.lines + 1
    if ctx.need_blank_line and #ctx.lines > 0 and ctx.lines[#ctx.lines] ~= "" then
      row = row + 1
    end
    ctx.targets[id] = row
  end
end

local function walk(ctx, node)
  if not node then
    return
  end
  if node.text then
    emit_inline_text(ctx, node.text)
    return
  end

  local tag = node.tag
  if not tag or tag == "root" then
    for _, child in ipairs(node.children or {}) do
      walk(ctx, child)
    end
    return
  end

  if SUPPRESSED_TAGS[tag] then
    return
  end

  record_target(ctx, node)

  if tag == "br" then
    if ctx.cur_started then
      flush_line(ctx)
    else
      ensure_line_started(ctx)
      flush_line(ctx)
    end
    return
  end

  if tag == "hr" then
    flush_line(ctx)
    ctx.need_blank_line = true
    ensure_line_started(ctx)
    local rule_w = math.max(4, ctx.width - vim.fn.strdisplaywidth(ctx.cur_line))
    ctx.cur_line = ctx.cur_line .. string.rep("─", rule_w)
    flush_line(ctx)
    ctx.need_blank_line = true
    return
  end

  if HEADING_HL[tag] then
    flush_line(ctx)
    ctx.need_blank_line = #ctx.lines > 0
    local level = tonumber(tag:sub(2))
    local start_row = #ctx.lines + (ctx.need_blank_line and 1 or 0)
    table.insert(ctx.active_hls, HEADING_HL[tag])
    for _, child in ipairs(node.children or {}) do
      walk(ctx, child)
    end
    table.remove(ctx.active_hls)
    flush_line(ctx)
    if ctx.lines[start_row + 1] and ctx.lines[start_row + 1] ~= "" then
      table.insert(ctx.headings, {
        row = start_row + 1,
        level = level,
        text = vim.trim(ctx.lines[start_row + 1]),
      })
    end
    ctx.need_blank_line = true
    return
  end

  if tag == "blockquote" then
    flush_line(ctx)
    ctx.need_blank_line = #ctx.lines > 0
    ctx.quote_depth = ctx.quote_depth + 1
    table.insert(ctx.active_hls, "@markup.quote")
    for _, child in ipairs(node.children or {}) do
      walk(ctx, child)
    end
    table.remove(ctx.active_hls)
    flush_line(ctx)
    ctx.quote_depth = ctx.quote_depth - 1
    ctx.need_blank_line = true
    return
  end

  if tag == "ul" or tag == "ol" then
    local nested = #ctx.list_stack > 0
    flush_line(ctx)
    if not nested and #ctx.lines > 0 then
      ctx.need_blank_line = true
    end
    table.insert(ctx.list_stack, { kind = tag, count = 0 })
    for _, child in ipairs(node.children or {}) do
      walk(ctx, child)
    end
    table.remove(ctx.list_stack)
    flush_line(ctx)
    if not nested then
      ctx.need_blank_line = true
    end
    return
  end

  if tag == "li" then
    flush_line(ctx)
    local depth = #ctx.list_stack
    local top = ctx.list_stack[depth]
    local marker
    if top and top.kind == "ol" then
      top.count = top.count + 1
      marker = string.format("%d. ", top.count)
    else
      marker = (depth % 2 == 1) and "• " or "◦ "
    end
    local base_indent = math.max(0, (depth - 1) * 2)
    local prev_indent = ctx.indent
    ctx.indent = base_indent
    local first_prefix = line_prefix(ctx) .. marker
    ensure_line_started(ctx, first_prefix)
    ctx.indent = base_indent + vim.fn.strdisplaywidth(marker)
    for _, child in ipairs(node.children or {}) do
      walk(ctx, child)
    end
    flush_line(ctx)
    ctx.indent = prev_indent
    return
  end

  if tag == "pre" then
    flush_line(ctx)
    ctx.need_blank_line = #ctx.lines > 0
    local function collect_raw(n, acc)
      if n.text then
        table.insert(acc, n.text)
      end
      for _, c in ipairs(n.children or {}) do
        collect_raw(c, acc)
      end
      return acc
    end
    local raw = table.concat(collect_raw(node, {}))
    raw = raw:gsub("^\n", ""):gsub("\n$", "")
    if ctx.need_blank_line and #ctx.lines > 0 and ctx.lines[#ctx.lines] ~= "" then
      table.insert(ctx.lines, "")
    end
    ctx.need_blank_line = false
    local prefix = line_prefix(ctx)
    for line in (raw .. "\n"):gmatch("(.-)\n") do
      table.insert(ctx.lines, prefix .. line)
    end
    ctx.need_blank_line = true
    return
  end

  if tag == "a" then
    local href = node.attrs and node.attrs.href
    local prev_href = ctx.active_href
    if href and href ~= "" then
      ctx.active_href = href
      table.insert(ctx.active_hls, "@markup.link")
    end
    for _, child in ipairs(node.children or {}) do
      walk(ctx, child)
    end
    if href and href ~= "" then
      table.remove(ctx.active_hls)
      ctx.active_href = prev_href
    end
    return
  end

  if INLINE_HL[tag] then
    table.insert(ctx.active_hls, INLINE_HL[tag])
    for _, child in ipairs(node.children or {}) do
      walk(ctx, child)
    end
    table.remove(ctx.active_hls)
    return
  end

  if BLOCK_TAGS[tag] then
    flush_line(ctx)
    if tag == "p" and #ctx.lines > 0 then
      ctx.need_blank_line = true
    end
    for _, child in ipairs(node.children or {}) do
      walk(ctx, child)
    end
    flush_line(ctx)
    if tag == "p" then
      ctx.need_blank_line = true
    end
    return
  end

  -- Generic inline / unknown tag: render children
  for _, child in ipairs(node.children or {}) do
    walk(ctx, child)
  end
end

function M.layout(dom, opts)
  local ctx = new_ctx(opts)
  walk(ctx, dom)
  flush_line(ctx)
  if #ctx.lines == 0 then
    ctx.lines = { "" }
  end
  return {
    lines = ctx.lines,
    highlights = ctx.highlights,
    links = ctx.links,
    targets = ctx.targets,
    headings = ctx.headings,
    code_blocks = ctx.code_blocks,
  }
end

return M
