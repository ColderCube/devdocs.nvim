local config = require("devdocs.config")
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
