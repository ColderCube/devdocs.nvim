local M = {}

local VOID_TAGS = {
  area = true,
  base = true,
  br = true,
  col = true,
  embed = true,
  hr = true,
  img = true,
  input = true,
  link = true,
  meta = true,
  param = true,
  source = true,
  track = true,
  wbr = true,
}

local RAW_TEXT_TAGS = {
  script = true,
  style = true,
  noscript = true,
}

local AUTO_CLOSE = {
  p = { p = true, div = true, h1 = true, h2 = true, h3 = true, h4 = true, h5 = true, h6 = true, ul = true, ol = true, pre = true, blockquote = true, table = true, hr = true },
  li = { li = true },
  dt = { dt = true, dd = true },
  dd = { dt = true, dd = true },
  td = { td = true, th = true, tr = true },
  th = { td = true, th = true, tr = true },
  tr = { tr = true },
}

local NAMED_ENTITIES = {
  lt = "<",
  gt = ">",
  amp = "&",
  quot = '"',
  apos = "'",
  nbsp = " ",
  mdash = "—",
  ndash = "–",
  hellip = "…",
  laquo = "«",
  raquo = "»",
  copy = "©",
  reg = "®",
  trade = "™",
  times = "×",
  divide = "÷",
  plusmn = "±",
  larr = "←",
  rarr = "→",
  uarr = "↑",
  darr = "↓",
  bull = "•",
  middot = "·",
  lsquo = "‘",
  rsquo = "’",
  ldquo = "“",
  rdquo = "”",
}

local function codepoint_to_utf8(cp)
  if not cp or cp < 0 or cp > 0x10FFFF then
    return nil
  end
  if cp <= 0x7F then
    return string.char(cp)
  elseif cp <= 0x7FF then
    return string.char(
      0xC0 + math.floor(cp / 0x40),
      0x80 + (cp % 0x40)
    )
  elseif cp <= 0xFFFF then
    return string.char(
      0xE0 + math.floor(cp / 0x1000),
      0x80 + (math.floor(cp / 0x40) % 0x40),
      0x80 + (cp % 0x40)
    )
  else
    return string.char(
      0xF0 + math.floor(cp / 0x40000),
      0x80 + (math.floor(cp / 0x1000) % 0x40),
      0x80 + (math.floor(cp / 0x40) % 0x40),
      0x80 + (cp % 0x40)
    )
  end
end

function M.decode_entities(str)
  if not str or not str:find("&", 1, true) then
    return str or ""
  end
  return (str:gsub("&([#]?[%a%d]+);", function(ent)
    if NAMED_ENTITIES[ent] then
      return NAMED_ENTITIES[ent]
    end
    local hex = ent:match("^#[xX]([%da-fA-F]+)$")
    if hex then
      return codepoint_to_utf8(tonumber(hex, 16)) or ("&" .. ent .. ";")
    end
    local dec = ent:match("^#(%d+)$")
    if dec then
      return codepoint_to_utf8(tonumber(dec, 10)) or ("&" .. ent .. ";")
    end
    return "&" .. ent .. ";"
  end))
end

local function parse_attrs(attr_str)
  local attrs = {}
  if not attr_str or attr_str == "" then
    return attrs
  end
  local i = 1
  local len = #attr_str
  while i <= len do
    -- skip whitespace and trailing slash
    local s, e = attr_str:find("^[%s/]+", i)
    if s then
      i = e + 1
    end
    if i > len then
      break
    end
    local name_s, name_e, name = attr_str:find("^([%w_%-:.]+)", i)
    if not name_s then
      i = i + 1
    else
      name = name:lower()
      i = name_e + 1
      local eq_s, eq_e = attr_str:find("^%s*=%s*", i)
      if eq_s then
        i = eq_e + 1
        local ch = attr_str:sub(i, i)
        if ch == '"' or ch == "'" then
          local close = attr_str:find(ch, i + 1, true)
          if close then
            attrs[name] = M.decode_entities(attr_str:sub(i + 1, close - 1))
            i = close + 1
          else
            attrs[name] = M.decode_entities(attr_str:sub(i + 1))
            i = len + 1
          end
        else
          local val_s, val_e, val = attr_str:find("^([^%s>\"'=]+)", i)
          if val_s then
            attrs[name] = M.decode_entities(val)
            i = val_e + 1
          else
            attrs[name] = ""
          end
        end
      else
        attrs[name] = ""
      end
    end
  end
  return attrs
end

local function push_text(parent, text)
  if text and text ~= "" then
    local last = parent.children[#parent.children]
    if last and last.text ~= nil then
      last.text = last.text .. text
    else
      table.insert(parent.children, { text = text })
    end
  end
end

function M.parse_lua(html)
  local root = { tag = "root", attrs = {}, children = {} }
  if not html or html == "" then
    return root
  end

  local stack = { root }
  local i = 1
  local len = #html

  while i <= len do
    local lt = html:find("<", i, true)
    if not lt then
      push_text(stack[#stack], M.decode_entities(html:sub(i)))
      break
    end

    if lt > i then
      push_text(stack[#stack], M.decode_entities(html:sub(i, lt - 1)))
    end

    -- HTML comment
    if html:sub(lt, lt + 3) == "<!--" then
      local close = html:find("-->", lt + 4, true)
      if close then
        i = close + 3
      else
        break
      end
    -- Doctype / declaration
    elseif html:sub(lt, lt + 1) == "<!" or html:sub(lt, lt + 1) == "<?" then
      local close = html:find(">", lt + 2, true)
      i = close and (close + 1) or (len + 1)
    -- Closing tag
    elseif html:sub(lt, lt + 1) == "</" then
      local tag_s, tag_e, tag = html:find("^</%s*([%a][%w%-:]*)%s*>", lt)
      if tag_s then
        tag = tag:lower()
        -- Pop back to matching ancestor if present
        local match_idx
        for k = #stack, 2, -1 do
          if stack[k].tag == tag then
            match_idx = k
            break
          end
        end
        if match_idx then
          for k = #stack, match_idx, -1 do
            stack[k] = nil
          end
        end
        i = tag_e + 1
      else
        push_text(stack[#stack], "<")
        i = lt + 1
      end
    else
      -- Opening tag: scan for '>' respecting quoted attribute values
      local name_s, name_e, tag = html:find("^<([%a][%w%-:]*)", lt)
      if not name_s then
        -- Stray '<' in text
        push_text(stack[#stack], "<")
        i = lt + 1
      else
        tag = tag:lower()
        local pos = name_e + 1
        local quote = nil
        local gt = nil
        while pos <= len do
          local c = html:sub(pos, pos)
          if quote then
            if c == quote then
              quote = nil
            end
          else
            if c == '"' or c == "'" then
              quote = c
            elseif c == ">" then
              gt = pos
              break
            end
          end
          pos = pos + 1
        end

        if not gt then
          push_text(stack[#stack], M.decode_entities(html:sub(lt)))
          break
        end

        local raw_attrs = html:sub(name_e + 1, gt - 1)
        local self_closing = raw_attrs:match("/%s*$") ~= nil
        local attrs = parse_attrs(raw_attrs)

        -- Auto-close implicitly closed elements (e.g., <p> inside <p>, <li> inside <li>)
        local top = stack[#stack]
        if top and AUTO_CLOSE[top.tag] and AUTO_CLOSE[top.tag][tag] then
          stack[#stack] = nil
        end

        local node = { tag = tag, attrs = attrs, children = {} }
        table.insert(stack[#stack].children, node)
        i = gt + 1

        if RAW_TEXT_TAGS[tag] and not self_closing then
          local close_pattern = "</%s*" .. tag .. "%s*>"
          local lower_tail = html:sub(i):lower()
          local cs, ce = lower_tail:find(close_pattern)
          if cs then
            local raw_body = html:sub(i, i + cs - 2)
            if raw_body ~= "" then
              table.insert(node.children, { text = raw_body })
            end
            i = i + ce
          else
            local raw_body = html:sub(i)
            if raw_body ~= "" then
              table.insert(node.children, { text = raw_body })
            end
            i = len + 1
          end
        elseif not VOID_TAGS[tag] and not self_closing then
          table.insert(stack, node)
        end
      end
    end
  end

  return root
end

local function ts_available()
  local ok = pcall(vim.treesitter.language.inspect, "html")
  return ok
end

local function append_dom_child(children, dom)
  if not dom then
    return
  end
  if dom.text ~= nil then
    local last = children[#children]
    if last and last.text ~= nil then
      last.text = last.text .. dom.text
    else
      table.insert(children, dom)
    end
    return
  end
  if dom.tag and VOID_TAGS[dom.tag] and #dom.children > 0 then
    local hoisted = dom.children
    dom.children = {}
    table.insert(children, dom)
    for _, h in ipairs(hoisted) do
      append_dom_child(children, h)
    end
    return
  end
  table.insert(children, dom)
end

local function ts_node_to_dom(node, src)
  local ntype = node:type()
  if ntype == "document" or ntype == "fragment" then
    local root = { tag = "root", attrs = {}, children = {} }
    local prev_end = nil
    for child in node:iter_children() do
      local _, _, sbyte = child:start()
      local _, _, ebyte = child:end_()
      if prev_end and sbyte > prev_end then
        local gap = src:sub(prev_end + 1, sbyte)
        if gap:match("^%s+$") then
          append_dom_child(root.children, { text = gap })
        end
      end
      append_dom_child(root.children, ts_node_to_dom(child, src))
      prev_end = ebyte
    end
    return root
  elseif ntype == "text" or ntype == "raw_text" then
    local txt = vim.treesitter.get_node_text(node, src)
    if ntype == "text" then
      txt = M.decode_entities(txt)
    end
    return { text = txt }
  elseif ntype == "entity" then
    return { text = M.decode_entities(vim.treesitter.get_node_text(node, src)) }
  elseif ntype == "element" or ntype == "script_element" or ntype == "style_element" then
    local tag = nil
    local attrs = {}
    local children = {}
    local prev_end = nil

    for child in node:iter_children() do
      local ctype = child:type()
      local _, _, sbyte = child:start()
      local _, _, ebyte = child:end_()
      if ctype == "start_tag" or ctype == "self_closing_tag" then
        prev_end = ebyte
        for sub in child:iter_children() do
          local stype = sub:type()
          if stype == "tag_name" then
            tag = vim.treesitter.get_node_text(sub, src):lower()
          elseif stype == "attribute" then
            local aname, aval
            for achild in sub:iter_children() do
              local atype = achild:type()
              if atype == "attribute_name" then
                aname = vim.treesitter.get_node_text(achild, src):lower()
              elseif atype == "quoted_attribute_value" then
                local raw = vim.treesitter.get_node_text(achild, src)
                aval = M.decode_entities(raw:sub(2, -2))
              elseif atype == "attribute_value" then
                aval = M.decode_entities(vim.treesitter.get_node_text(achild, src))
              end
            end
            if aname then
              attrs[aname] = aval or ""
            end
          end
        end
      elseif ctype == "end_tag" or ctype == "erroneous_end_tag" then
        if prev_end and sbyte > prev_end then
          local gap = src:sub(prev_end + 1, sbyte)
          if gap:match("^%s+$") then
            append_dom_child(children, { text = gap })
          end
        end
        prev_end = ebyte
      else
        if prev_end and sbyte > prev_end then
          local gap = src:sub(prev_end + 1, sbyte)
          if gap:match("^%s+$") then
            append_dom_child(children, { text = gap })
          end
        end
        append_dom_child(children, ts_node_to_dom(child, src))
        prev_end = ebyte
      end
    end

    if tag then
      return { tag = tag, attrs = attrs, children = children }
    end
  end
  return nil
end

function M.parse(html)
  if not html or html == "" then
    return { tag = "root", attrs = {}, children = {} }
  end
  if ts_available() then
    local ok, dom = pcall(function()
      local parser = vim.treesitter.get_string_parser(html, "html")
      local trees = parser:parse()
      if trees and trees[1] then
        return ts_node_to_dom(trees[1]:root(), html)
      end
      return nil
    end)
    if ok and dom then
      return dom
    end
  end
  return M.parse_lua(html)
end

return M
