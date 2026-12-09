local M = {}

function M.file(p)
  if not p then
    return ""
  end
  local hash = p:find("#", 1, true)
  if hash then
    return p:sub(1, hash - 1)
  end
  return p
end

function M.fragment(p)
  if not p then
    return nil
  end
  local hash = p:find("#", 1, true)
  if not hash then
    return nil
  end
  local frag = p:sub(hash + 1)
  if frag == "" then
    return nil
  end
  return frag
end

function M.is_internal(url)
  if not url or url == "" then
    return false
  end
  if url:match("^//") then
    return false
  end
  if url:match("^[%a][%w%+%-%.]*:") then
    return false
  end
  return true
end

function M.hex_encode(str)
  return (str:gsub("([^%w%-_%.~])", function(c)
    return string.format("%%%02X", string.byte(c))
  end))
end

function M.hex_decode(str)
  if not str then
    return ""
  end
  return (str:gsub("%%(%x%x)", function(hex)
    return string.char(tonumber(hex, 16))
  end))
end

local function normalize_segments(p)
  local segs = {}
  for part in p:gmatch("[^/]+") do
    if part == ".." then
      if #segs > 0 then
        table.remove(segs)
      end
    elseif part ~= "." and part ~= "" then
      table.insert(segs, part)
    end
  end
  return table.concat(segs, "/")
end

function M.expand(href, base)
  base = base or ""
  if not href or href == "" then
    return M.file(base)
  end

  local first = href:sub(1, 1)
  if first == "#" then
    return M.file(base) .. href
  end

  local href_file = M.file(href)
  local href_frag = M.fragment(href)
  local resolved

  if first == "/" then
    resolved = normalize_segments(href_file)
  else
    local base_file = M.file(base)
    local base_dir = base_file:match("^(.*)/[^/]*$") or ""
    if base_dir ~= "" then
      resolved = normalize_segments(base_dir .. "/" .. href_file)
    else
      resolved = normalize_segments(href_file)
    end
  end

  if href_frag then
    return resolved .. "#" .. href_frag
  end
  return resolved
end

function M.entry_url(site_url, entry)
  local file_part = M.file(entry.path)
  local frag = entry.fragment or M.fragment(entry.path)
  local rel = frag and (file_part .. "#" .. frag) or file_part
  return string.format("%s/%s/%s", site_url, entry.doc.slug, rel)
end

return M
