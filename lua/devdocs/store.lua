local config = require("devdocs.config")

local M = {}

M.DATA_FORMAT_VERSION = 1

local function hex_encode(str)
  return (str:gsub("([^%w%-_%.~])", function(c)
    return string.format("%%%02X", string.byte(c))
  end))
end

local function write_file(path, data)
  local fd, err = vim.uv.fs_open(path, "w", 420) -- 0644
  if not fd then
    error("failed to open file for writing: " .. path .. " (" .. tostring(err) .. ")")
  end
  local ok, werr = vim.uv.fs_write(fd, data, 0)
  vim.uv.fs_close(fd)
  if not ok then
    error("failed to write file: " .. path .. " (" .. tostring(werr) .. ")")
  end
end

local function read_file(path)
  local fd, err = vim.uv.fs_open(path, "r", 420)
  if not fd then
    return nil, err
  end
  local stat = vim.uv.fs_fstat(fd)
  local data = stat and vim.uv.fs_read(fd, stat.size, 0) or nil
  vim.uv.fs_close(fd)
  return data
end

local function http_get(url)
  local ok, body = config.get().http_get(url)
  if not ok then
    error("HTTP request failed for " .. url .. ": " .. tostring(body))
  end
  return body
end

function M.page_filename(page_path)
  local file_part = page_path:match("^([^#]*)") or page_path
  return hex_encode(file_part .. ".html")
end

function M.available_docs()
  local url = string.format("%s/docs.json", config.get().site_url)
  local raw = http_get(url)
  local ok, docs = pcall(vim.json.decode, raw)
  if not ok or type(docs) ~= "table" then
    error("Failed to parse docs.json")
  end
  return docs
end

function M.doc_metadata(slug)
  local meta_path = vim.fs.joinpath(config.get().data_dir, slug, "metadata.json")
  local raw = read_file(meta_path)
  if not raw then
    error(string.format("Document `%s' is not installed", slug))
  end
  local ok, meta = pcall(vim.json.decode, raw)
  if not ok or type(meta) ~= "table" then
    error(string.format("Corrupt metadata for `%s'", slug))
  end
  if meta.version ~= M.DATA_FORMAT_VERSION then
    error("Please run `:DevdocsUpdateAll`")
  end
  return meta.doc
end

function M.installed_docs()
  local data_dir = config.get().data_dir
  if vim.fn.isdirectory(data_dir) == 0 then
    return {}
  end
  local docs = {}
  for name, kind in vim.fs.dir(data_dir) do
    if kind == "directory" and not vim.startswith(name, ".") then
      local ok, doc = pcall(M.doc_metadata, name)
      if ok and doc then
        table.insert(docs, doc)
      end
    end
  end
  table.sort(docs, function(a, b)
    return (a.slug or "") < (b.slug or "")
  end)
  return docs
end

function M.read_index(slug)
  local idx_path = vim.fs.joinpath(config.get().data_dir, slug, "index.json")
  local raw = read_file(idx_path)
  if not raw then
    error(string.format("Index missing for `%s'", slug))
  end
  local ok, idx = pcall(vim.json.decode, raw)
  if not ok or type(idx) ~= "table" then
    error(string.format("Corrupt index for `%s'", slug))
  end
  return idx
end

function M.read_page(slug, page_path)
  local fpath = vim.fs.joinpath(config.get().data_dir, slug, M.page_filename(page_path))
  local raw = read_file(fpath)
  if not raw then
    error(string.format("Page `%s' not found in `%s'", page_path, slug))
  end
  return raw
end

function M.install(slug_or_doc)
  local cfg = config.get()
  local doc = slug_or_doc
  if type(doc) == "string" then
    local avail = M.available_docs()
    local found
    for _, item in ipairs(avail) do
      if item.slug == doc then
        found = item
        break
      end
    end
    if not found then
      error("No such document: " .. doc)
    end
    doc = found
  end

  vim.fn.mkdir(cfg.data_dir, "p")
  local slug = doc.slug
  local mtime = tostring(doc.mtime or "")
  local temp_dir = vim.fs.joinpath(cfg.data_dir, ".tmp-" .. slug .. "-" .. tostring(vim.uv.hrtime()))
  vim.fn.mkdir(temp_dir, "p")

  local ok, err = pcall(function()
    local db_url = string.format("%s/%s/db.json?%s", cfg.cdn_url, slug, mtime)
    local db_raw = http_get(db_url)
    local db_ok, db = pcall(vim.json.decode, db_raw)
    if not db_ok or type(db) ~= "table" then
      error("Failed to parse db.json for " .. slug)
    end

    local pages = {}
    for key, html in pairs(db) do
      table.insert(pages, key)
      write_file(vim.fs.joinpath(temp_dir, M.page_filename(key)), tostring(html))
    end
    table.sort(pages)

    local idx_url = string.format("%s/%s/index.json?%s", cfg.cdn_url, slug, mtime)
    local idx_raw = http_get(idx_url)
    local idx_ok, index = pcall(vim.json.decode, idx_raw)
    if not idx_ok or type(index) ~= "table" then
      error("Failed to parse index.json for " .. slug)
    end
    index.pages = pages

    write_file(vim.fs.joinpath(temp_dir, "index.json"), vim.json.encode(index))
    write_file(
      vim.fs.joinpath(temp_dir, "metadata.json"),
      vim.json.encode({ version = M.DATA_FORMAT_VERSION, doc = doc })
    )
  end)

  if not ok then
    vim.fn.delete(temp_dir, "rf")
    error(err)
  end

  local dest = vim.fs.joinpath(cfg.data_dir, slug)
  if vim.fn.isdirectory(dest) == 1 then
    vim.fn.delete(dest, "rf")
  end
  local renamed, rerr = vim.uv.fs_rename(temp_dir, dest)
  if not renamed then
    vim.fn.delete(temp_dir, "rf")
    error("Failed to finalize install for " .. slug .. ": " .. tostring(rerr))
  end

  return doc
end

return M
