local config = require("devdocs.config")
local path = require("devdocs.path")
local store = require("devdocs.store")
local viewer = require("devdocs.viewer")

local M = {}

function M.setup(opts)
  return config.setup(opts)
end

function M.installed_docs()
  return store.installed_docs()
end

function M.available_docs()
  return store.available_docs()
end

function M.install(slug)
  if not slug or slug == "" then
    local avail = store.available_docs()
    vim.ui.select(avail, {
      prompt = "Install DevDocs documentation:",
      format_item = function(doc)
        return doc.slug
      end,
    }, function(choice)
      if choice then
        store.install(choice)
        vim.notify(string.format("Document `%s' installed", choice.slug), vim.log.levels.INFO)
      end
    end)
    return
  end
  local doc = store.install(slug)
  vim.notify(string.format("Document `%s' installed", doc.slug), vim.log.levels.INFO)
  return doc
end

function M.delete(slug)
  if not slug or slug == "" then
    local docs = store.installed_docs()
    if #docs == 0 then
      vim.notify("No DevDocs documents installed.", vim.log.levels.WARN)
      return
    end
    vim.ui.select(docs, {
      prompt = "Delete DevDocs documentation:",
      format_item = function(doc)
        return doc.slug
      end,
    }, function(choice)
      if choice then
        store.delete(choice.slug)
        vim.notify(string.format("Document `%s' deleted", choice.slug), vim.log.levels.INFO)
      end
    end)
    return
  end
  store.delete(slug)
  vim.notify(string.format("Document `%s' deleted", slug), vim.log.levels.INFO)
end

function M.update_all(opts)
  return store.update_all(opts)
end

function M.open(slug, page_path, fragment)
  local doc = store.doc_metadata(slug)
  local idx = store.read_index(slug)
  local target_file = path.file(page_path)
  local target_frag = fragment or path.fragment(page_path)

  local entry = nil
  for _, it in ipairs(idx.entries or {}) do
    if it.path == page_path or it.path == target_file then
      entry = {
        name = it.name,
        path = it.path,
        type = it.type,
        doc = doc,
        fragment = target_frag,
      }
      break
    end
  end

  if not entry then
    entry = {
      name = page_path,
      path = target_file,
      doc = doc,
      fragment = target_frag,
    }
  end

  return viewer.render(entry)
end

function M.peruse(slug)
  if slug and slug ~= "" then
    local doc = store.doc_metadata(slug)
    return viewer.goto_page(doc, 1)
  end
  local docs = store.installed_docs()
  if #docs == 0 then
    vim.notify("No DevDocs documents installed. Run :DevdocsInstall first.", vim.log.levels.WARN)
    return
  end
  vim.ui.select(docs, {
    prompt = "Peruse DevDocs documentation:",
    format_item = function(doc)
      return doc.slug
    end,
  }, function(choice)
    if choice then
      viewer.goto_page(choice, 1)
    end
  end)
end

function M.search(query)
  query = query or vim.fn.expand("<cword>")
  local url = string.format("%s/#q=%s", config.get().site_url, path.hex_encode(query))
  vim.ui.open(url)
  return url
end

function M.lookup()
  local docs = store.installed_docs()
  if #docs == 0 then
    vim.notify("No DevDocs documents installed. Run :DevdocsInstall first.", vim.log.levels.WARN)
    return
  end

  local entries = {}
  for _, doc in ipairs(docs) do
    local idx = store.read_index(doc.slug)
    for _, entry in ipairs(idx.entries or {}) do
      table.insert(entries, {
        name = entry.name,
        path = entry.path,
        type = entry.type,
        doc = doc,
      })
    end
  end

  vim.ui.select(entries, {
    prompt = "DevDocs lookup:",
    format_item = function(item)
      local title = item.doc.name or item.doc.slug
      if item.type and item.type ~= "" then
        return string.format("%s  (%s%s%s)", item.name, title, config.get().separator, item.type)
      end
      return string.format("%s  (%s)", item.name, title)
    end,
  }, function(choice)
    if choice then
      viewer.render(choice)
    end
  end)
end

return M
