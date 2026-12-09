local cache = require("devdocs.cache")
local config = require("devdocs.config")
local path = require("devdocs.path")

local M = {}

M.DATA_FORMAT_VERSION = 1

local function validate_slug(slug)
  if type(slug) ~= "string" or slug == "" or slug:find("/", 1, true) or slug:find("\\", 1, true) or slug:find("..", 1, true) or vim.startswith(slug, ".") then
    error("Invalid document slug: " .. tostring(slug))
  end
end

local function write_file(fpath, data)
  local fd, err = vim.uv.fs_open(fpath, "w", 420)
  if not fd then
    error("failed to open file for writing: " .. fpath .. " (" .. tostring(err) .. ")")
  end
  local ok, werr = vim.uv.fs_write(fd, data, 0)
  vim.uv.fs_close(fd)
  if not ok then
    error("failed to write file: " .. fpath .. " (" .. tostring(werr) .. ")")
  end
end

local function read_file(fpath)
  local fd, err = vim.uv.fs_open(fpath, "r", 420)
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

local function http_get_async(url, cb)
  local cfg = config.get()
  if cfg.http_get_async then
    cfg.http_get_async(url, cb)
    return
  end
  if cfg.http_get ~= config.defaults.http_get then
    vim.schedule(function()
      local ok, body = cfg.http_get(url)
      cb(ok, body)
    end)
    return
  end
  vim.system({ "curl", "-fsSL", url }, { text = false }, function(res)
    vim.schedule(function()
      if res.code ~= 0 then
        cb(false, res.stderr or ("curl exited with code " .. tostring(res.code)))
      else
        cb(true, res.stdout or "")
      end
    end)
  end)
end

function M.page_filename(page_path)
  local file_part = path.file(page_path)
  return path.hex_encode(file_part .. ".html")
end

function M.available_docs()
  return cache.get_or_compute("available_docs", function()
    local url = string.format("%s/docs.json", config.get().site_url)
    local raw = http_get(url)
    local ok, docs = pcall(vim.json.decode, raw)
    if not ok or type(docs) ~= "table" then
      error("Failed to parse docs.json")
    end
    return docs
  end)
end

function M.doc_metadata(slug)
  validate_slug(slug)
  local meta_path = vim.fs.joinpath(config.get().data_dir, slug, "metadata.mpack")
  local raw = read_file(meta_path)
  if not raw then
    error(string.format("Document `%s' is not installed", slug))
  end
  local ok, meta = pcall(vim.mpack.decode, raw)
  if not ok or type(meta) ~= "table" then
    error(string.format("Corrupt metadata for `%s'", slug))
  end
  if meta.version ~= M.DATA_FORMAT_VERSION then
    error("Please run `:DevdocsUpdateAll`")
  end
  return meta.doc
end

local function installed_slugs()
  local data_dir = config.get().data_dir
  if vim.fn.isdirectory(data_dir) == 0 then
    return {}
  end
  local slugs = {}
  for name, kind in vim.fs.dir(data_dir) do
    if kind == "directory" and not vim.startswith(name, ".") then
      table.insert(slugs, name)
    end
  end
  table.sort(slugs)
  return slugs
end

function M.installed_docs()
  local docs = {}
  for _, name in ipairs(installed_slugs()) do
    local ok, doc = pcall(M.doc_metadata, name)
    if ok and doc then
      table.insert(docs, doc)
    end
  end
  return docs
end

function M.read_index(slug)
  validate_slug(slug)
  return cache.get_or_compute("index:" .. slug, function()
    local idx_path = vim.fs.joinpath(config.get().data_dir, slug, "index.mpack")
    local raw = read_file(idx_path)
    if not raw then
      error(string.format("Index missing for `%s'", slug))
    end
    local ok, idx = pcall(vim.mpack.decode, raw)
    if not ok or type(idx) ~= "table" then
      error(string.format("Corrupt index for `%s'", slug))
    end
    return idx
  end)
end

function M.read_page(slug, page_path)
  validate_slug(slug)
  local fpath = vim.fs.joinpath(config.get().data_dir, slug, M.page_filename(page_path))
  local raw = read_file(fpath)
  if not raw then
    error(string.format("Page `%s' not found in `%s'", page_path, slug))
  end
  return raw
end

local function finalize_install(doc, db_raw, idx_raw)
  local cfg = config.get()
  local slug = doc.slug
  validate_slug(slug)
  vim.fn.mkdir(cfg.data_dir, "p")

  local temp_dir = vim.fs.joinpath(cfg.data_dir, ".tmp-" .. slug .. "-" .. tostring(vim.uv.hrtime()))
  vim.fn.mkdir(temp_dir, "p")

  local ok, err = pcall(function()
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

    local idx_ok, index = pcall(vim.json.decode, idx_raw)
    if not idx_ok or type(index) ~= "table" then
      error("Failed to parse index.json for " .. slug)
    end
    index.pages = pages

    write_file(vim.fs.joinpath(temp_dir, "index.mpack"), vim.mpack.encode(index))
    write_file(
      vim.fs.joinpath(temp_dir, "metadata.mpack"),
      vim.mpack.encode({ version = M.DATA_FORMAT_VERSION, doc = doc })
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

  cache.invalidate("index:" .. slug)
  cache.invalidate("entries:")
  return doc
end

local function resolve_doc(slug_or_doc)
  if type(slug_or_doc) == "table" then
    return slug_or_doc
  end
  local avail = M.available_docs()
  for _, item in ipairs(avail) do
    if item.slug == slug_or_doc then
      return item
    end
  end
  error("No such document: " .. tostring(slug_or_doc))
end

function M.install(slug_or_doc)
  local cfg = config.get()
  local doc = resolve_doc(slug_or_doc)
  local slug = doc.slug
  local mtime = tostring(doc.mtime or "")

  local db_raw = http_get(string.format("%s/%s/db.json?%s", cfg.cdn_url, slug, mtime))
  local idx_raw = http_get(string.format("%s/%s/index.json?%s", cfg.cdn_url, slug, mtime))
  return finalize_install(doc, db_raw, idx_raw)
end

function M.install_async(slug_or_doc, cb)
  cb = cb or function() end
  local cfg = config.get()

  local ok_doc, doc = pcall(resolve_doc, slug_or_doc)
  if not ok_doc then
    vim.schedule(function() cb(doc, nil) end)
    return
  end

  local slug = doc.slug
  local mtime = tostring(doc.mtime or "")
  local db_url = string.format("%s/%s/db.json?%s", cfg.cdn_url, slug, mtime)
  local idx_url = string.format("%s/%s/index.json?%s", cfg.cdn_url, slug, mtime)

  local db_raw, idx_raw
  local failed = false
  local pending = 2

  local function on_done()
    if failed then
      return
    end
    pending = pending - 1
    if pending == 0 then
      local ok, res = pcall(finalize_install, doc, db_raw, idx_raw)
      if ok then
        cb(nil, res)
      else
        cb(res, nil)
      end
    end
  end

  http_get_async(db_url, function(ok, body)
    if not ok then
      if not failed then
        failed = true
        cb("HTTP request failed for " .. db_url .. ": " .. tostring(body), nil)
      end
      return
    end
    db_raw = body
    on_done()
  end)

  http_get_async(idx_url, function(ok, body)
    if not ok then
      if not failed then
        failed = true
        cb("HTTP request failed for " .. idx_url .. ": " .. tostring(body), nil)
      end
      return
    end
    idx_raw = body
    on_done()
  end)
end

function M.delete(slug)
  validate_slug(slug)
  local dest = vim.fs.joinpath(config.get().data_dir, slug)
  if vim.fn.isdirectory(dest) == 0 then
    error(string.format("Document `%s' is not installed", slug))
  end
  vim.fn.delete(dest, "rf")
  cache.invalidate("index:" .. slug)
  cache.invalidate("entries:")
end

function M.outdated_docs()
  local installed_set = {}
  for _, slug in ipairs(installed_slugs()) do
    installed_set[slug] = true
  end

  local outdated = {}
  for _, remote in ipairs(M.available_docs()) do
    if installed_set[remote.slug] then
      local ok, local_meta = pcall(M.doc_metadata, remote.slug)
      local local_mtime = (ok and local_meta and local_meta.mtime) or 0
      if not ok or local_mtime < (remote.mtime or 0) then
        table.insert(outdated, remote)
      end
    end
  end
  return outdated
end

function M.update_all(opts)
  opts = opts or {}
  cache.invalidate("available_docs")
  local outdated = M.outdated_docs()
  if #outdated == 0 then
    vim.notify("All DevDocs documents are up to date.", vim.log.levels.INFO)
    return {}
  end

  if opts.confirm ~= false then
    local slugs = vim.tbl_map(function(d) return d.slug end, outdated)
    local choice = vim.fn.confirm(
      string.format("Update %d document(s): %s?", #outdated, table.concat(slugs, ", ")),
      "&Yes\n&No",
      2
    )
    if choice ~= 1 then
      return {}
    end
  end

  local updated = {}
  for _, doc in ipairs(outdated) do
    M.install(doc)
    table.insert(updated, doc)
  end
  vim.notify(string.format("Updated %d DevDocs document(s).", #updated), vim.log.levels.INFO)
  return updated
end

return M
