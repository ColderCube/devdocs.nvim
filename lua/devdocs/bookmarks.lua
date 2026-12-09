local config = require("devdocs.config")
local path = require("devdocs.path")

local M = {}

local function bookmarks_file()
  return vim.fs.joinpath(config.get().data_dir, "bookmarks.mpack")
end

local function write_list(items)
  local dir = config.get().data_dir
  vim.fn.mkdir(dir, "p")
  local fpath = bookmarks_file()
  local fd, err = vim.uv.fs_open(fpath, "w", 420)
  if not fd then
    error("failed to write bookmarks: " .. tostring(err))
  end
  vim.uv.fs_write(fd, vim.mpack.encode(items), 0)
  vim.uv.fs_close(fd)
end

function M.list()
  local fpath = bookmarks_file()
  local fd = vim.uv.fs_open(fpath, "r", 420)
  if not fd then
    return {}
  end
  local stat = vim.uv.fs_fstat(fd)
  local raw = stat and vim.uv.fs_read(fd, stat.size, 0) or nil
  vim.uv.fs_close(fd)
  if not raw or raw == "" then
    return {}
  end
  local ok, data = pcall(vim.mpack.decode, raw)
  if not ok or type(data) ~= "table" then
    return {}
  end
  return data
end

function M.add(entry)
  if not entry or not entry.doc or not entry.path then
    error("Invalid DevDocs entry for bookmark")
  end
  local slug = entry.doc.slug
  local file_part = path.file(entry.path)
  local frag = entry.fragment or path.fragment(entry.path)

  local items = M.list()
  for _, bm in ipairs(items) do
    if bm.slug == slug and bm.path == file_part and bm.fragment == frag then
      return bm
    end
  end

  local record = {
    slug = slug,
    path = file_part,
    fragment = frag,
    name = entry.name or entry.path,
    title = (entry.doc.version and entry.doc.version ~= "")
        and (entry.doc.name .. " " .. entry.doc.version)
      or (entry.doc.name or slug),
  }
  table.insert(items, record)
  write_list(items)
  return record
end

function M.remove(slug, page_path, fragment)
  local file_part = path.file(page_path)
  local frag = fragment or path.fragment(page_path)
  local items = M.list()
  local kept = {}
  local removed = false
  for _, bm in ipairs(items) do
    if bm.slug == slug and bm.path == file_part and bm.fragment == frag then
      removed = true
    else
      table.insert(kept, bm)
    end
  end
  if removed then
    write_list(kept)
  end
  return removed
end

function M.pick()
  local items = M.list()
  if #items == 0 then
    vim.notify("No DevDocs bookmarks saved.", vim.log.levels.INFO)
    return
  end
  vim.ui.select(items, {
    prompt = "DevDocs bookmarks:",
    format_item = function(bm)
      local loc = bm.fragment and (bm.path .. "#" .. bm.fragment) or bm.path
      return string.format("%s  (%s — %s)", bm.name, bm.title or bm.slug, loc)
    end,
  }, function(choice)
    if choice then
      require("devdocs").open(choice.slug, choice.path, choice.fragment)
    end
  end)
end

return M
