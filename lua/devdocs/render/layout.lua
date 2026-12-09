local code_hl = require("devdocs.render.code")
local config = require("devdocs.config")
local tags = require("devdocs.render.tags")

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
  local ctx = {
    lines = {},
    highlights = {},
    links = {},
    targets = {},
    headings = {},
    code_blocks = {},
    doc = opts.doc,
    rendering_functions = opts.rendering_functions or config.get().rendering_functions,
    width = opts.width or 80,
    fontify_code_blocks = opts.fontify_code_blocks ~= false,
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
  return ctx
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

  local custom = tags.resolve(tag, ctx.doc, ctx.rendering_functions)
  if custom then
    custom(node, ctx, function(child)
      walk(ctx, child)
    end)
    return
  end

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

  if tag == "dl" then
    flush_line(ctx)
    if #ctx.lines > 0 then
      ctx.need_blank_line = true
    end
    for _, child in ipairs(node.children or {}) do
      walk(ctx, child)
    end
    flush_line(ctx)
    ctx.need_blank_line = true
    return
  end

  if tag == "dt" then
    flush_line(ctx)
    table.insert(ctx.active_hls, "@markup.strong")
    for _, child in ipairs(node.children or {}) do
      walk(ctx, child)
    end
    table.remove(ctx.active_hls)
    flush_line(ctx)
    return
  end

  if tag == "dd" then
    flush_line(ctx)
    ctx.indent = ctx.indent + 2
    for _, child in ipairs(node.children or {}) do
      walk(ctx, child)
    end
    flush_line(ctx)
    ctx.indent = math.max(0, ctx.indent - 2)
    return
  end

  if tag == "table" then
    flush_line(ctx)
    if #ctx.lines > 0 then
      ctx.need_blank_line = true
    end

    local function render_cell(cell_node)
      local sub = new_ctx({
        width = 100000,
        doc = ctx.doc,
        rendering_functions = ctx.rendering_functions,
        fontify_code_blocks = false,
      })
      sub.emit_text = function(t)
        emit_inline_text(sub, t)
      end
      for _, child in ipairs(cell_node.children or {}) do
        walk(sub, child)
      end
      flush_line(sub)

      -- Flatten any multi-line cell content into a single line while preserving exact byte offsets
      local parts = {}
      local row_offset = {}
      local cur_len = 0
      for r0, line in ipairs(sub.lines) do
        local idx0 = r0 - 1
        local trimmed = vim.trim(line)
        if trimmed ~= "" then
          local lead = #(line:match("^(%s*)") or "")
          if #parts > 0 then
            table.insert(parts, " ")
            cur_len = cur_len + 1
          end
          row_offset[idx0] = cur_len - lead
          table.insert(parts, trimmed)
          cur_len = cur_len + #trimmed
        end
      end

      local text = table.concat(parts)
      local links = {}
      for _, l in ipairs(sub.links) do
        local off = row_offset[l.row]
        if off then
          local c1 = math.max(0, l.col + off)
          local c2 = math.min(#text, l.end_col + off)
          if c2 > c1 then
            table.insert(links, { col = c1, end_col = c2, href = l.href })
          end
        end
      end

      local hls = {}
      for _, h in ipairs(sub.highlights) do
        local off = row_offset[h.row]
        if off then
          local c1 = math.max(0, h.col + off)
          local c2 = math.min(#text, h.end_col + off)
          if c2 > c1 then
            table.insert(hls, { col = c1, end_col = c2, hl_group = h.hl_group, priority = h.priority })
          end
        end
      end

      return { text = text, links = links, highlights = hls, targets = sub.targets }
    end

    local rows = {}
    local function collect_rows(n, in_head)
      for _, c in ipairs(n.children or {}) do
        if c.tag == "thead" then
          collect_rows(c, true)
        elseif c.tag == "tbody" or c.tag == "tfoot" then
          collect_rows(c, false)
        elseif c.tag == "tr" then
          local cells = {}
          local is_header = in_head
          for _, cell in ipairs(c.children or {}) do
            if cell.tag == "th" or cell.tag == "td" then
              if cell.tag == "th" then
                is_header = true
              end
              table.insert(cells, render_cell(cell))
            end
          end
          if #cells > 0 then
            table.insert(rows, { cells = cells, is_header = is_header })
          end
        end
      end
    end
    collect_rows(node, false)

    if #rows == 0 then
      return
    end

    local num_cols = 0
    for _, r in ipairs(rows) do
      if #r.cells > num_cols then
        num_cols = #r.cells
      end
    end

    local col_widths = {}
    for c = 1, num_cols do
      col_widths[c] = 1
    end
    for _, r in ipairs(rows) do
      for c = 1, num_cols do
        local cell = r.cells[c]
        local txt = cell and cell.text or ""
        local w = vim.fn.strdisplaywidth(txt)
        if w > col_widths[c] then
          col_widths[c] = w
        end
      end
    end

    if ctx.need_blank_line and #ctx.lines > 0 and ctx.lines[#ctx.lines] ~= "" then
      table.insert(ctx.lines, "")
    end
    ctx.need_blank_line = false
    local prefix = line_prefix(ctx)

    local function border(left, mid, right)
      local segs = {}
      for c = 1, num_cols do
        table.insert(segs, string.rep("─", col_widths[c] + 2))
      end
      return prefix .. left .. table.concat(segs, mid) .. right
    end

    table.insert(ctx.lines, border("┌", "┬", "┐"))
    for idx, r in ipairs(rows) do
      local row0 = #ctx.lines
      local parts = { prefix .. "│" }
      local cur_bytes = #parts[1]
      for c = 1, num_cols do
        local cell = r.cells[c]
        local txt = cell and cell.text or ""
        local pad = col_widths[c] - vim.fn.strdisplaywidth(txt)
        local seg = " " .. txt .. string.rep(" ", pad + 1)
        local text_start = cur_bytes + 1

        if r.is_header and #txt > 0 then
          table.insert(ctx.highlights, {
            row = row0,
            col = text_start,
            end_col = text_start + #txt,
            hl_group = "@markup.strong",
            priority = 95,
          })
        end

        if cell then
          for _, l in ipairs(cell.links) do
            table.insert(ctx.links, {
              row = row0,
              col = text_start + l.col,
              end_col = text_start + l.end_col,
              href = l.href,
            })
          end
          for _, h in ipairs(cell.highlights) do
            table.insert(ctx.highlights, {
              row = row0,
              col = text_start + h.col,
              end_col = text_start + h.end_col,
              hl_group = h.hl_group,
              priority = h.priority or 100,
            })
          end
          for id in pairs(cell.targets) do
            ctx.targets[id] = row0 + 1
          end
        end

        table.insert(parts, seg .. "│")
        cur_bytes = cur_bytes + #seg + #"│"
      end
      table.insert(ctx.lines, table.concat(parts))
      if r.is_header and idx < #rows then
        table.insert(ctx.lines, border("├", "┼", "┤"))
      end
    end
    table.insert(ctx.lines, border("└", "┴", "┘"))
    ctx.need_blank_line = true
    return
  end

  if tag == "pre" then
    flush_line(ctx)
    ctx.need_blank_line = #ctx.lines > 0
    local lang = node.attrs and node.attrs["data-language"]
    if not lang then
      for _, c in ipairs(node.children or {}) do
        if c.tag == "code" and c.attrs then
          lang = c.attrs["data-language"]
          if not lang and c.attrs.class then
            lang = c.attrs.class:match("language%-([%w_%-%+]+)") or c.attrs.class:match("lang%-([%w_%-%+]+)")
          end
          break
        end
      end
    end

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
    local start_row = #ctx.lines
    local code_lines = vim.split(raw, "\n", { plain = true })
    for i, line in ipairs(code_lines) do
      local full = prefix .. line
      table.insert(ctx.lines, full)
      if #full > 0 then
        table.insert(ctx.highlights, {
          row = start_row + i - 1,
          col = 0,
          end_col = #full,
          hl_group = "DevdocsCodeBlock",
          priority = 80,
        })
      end
    end

    table.insert(ctx.code_blocks, {
      start_row = start_row,
      end_row = start_row + #code_lines - 1,
      lang = code_hl.normalize_lang(lang),
      text = raw,
    })

    if ctx.fontify_code_blocks and lang and raw ~= "" then
      local ts_hls = code_hl.highlight(raw, lang, start_row, #prefix)
      for _, h in ipairs(ts_hls) do
        table.insert(ctx.highlights, h)
      end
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
  ctx.emit_text = function(text)
    emit_inline_text(ctx, text)
  end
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
