local cache = require("devdocs.cache")
local config = require("devdocs.config")
local store = require("devdocs.store")

local M = {}

function M.doc_title(doc)
  if doc.version and doc.version ~= "" then
    return string.format("%s %s", doc.name or doc.slug, doc.version)
  end
  return doc.name or doc.slug
end

function M.entries(docs)
  if not docs or #docs == 0 then
    return {}
  end

  local slugs = {}
  for _, d in ipairs(docs) do
    table.insert(slugs, d.slug)
  end
  table.sort(slugs)
  local key = "entries:" .. table.concat(slugs, ",")

  return cache.get_or_compute(key, function()
    local sep = config.get().separator
    local counts = {}
    local raw = {}

    for _, doc in ipairs(docs) do
      local idx = store.read_index(doc.slug)
      for _, entry in ipairs(idx.entries or {}) do
        local name = entry.name or entry.path
        local n = (counts[name] or 0) + 1
        counts[name] = n
        table.insert(raw, {
          name = name,
          seq = n,
          path = entry.path,
          type = entry.type,
          doc = doc,
        })
      end
    end

    local result = {}
    for _, it in ipairs(raw) do
      local display = (counts[it.name] == 1) and it.name or string.format("%s (%d)", it.name, it.seq)
      local title = M.doc_title(it.doc)
      local annotation = (it.type and it.type ~= "") and (title .. sep .. it.type) or title
      table.insert(result, {
        display = display,
        name = it.name,
        path = it.path,
        type = it.type,
        doc = it.doc,
        annotation = annotation,
      })
    end
    return result
  end)
end

return M
