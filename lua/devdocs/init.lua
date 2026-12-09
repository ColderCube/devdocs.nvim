local bookmarks = require("devdocs.bookmarks")
local config = require("devdocs.config")
local index = require("devdocs.index")
local path = require("devdocs.path")
local pickers = require("devdocs.pickers")
local render = require("devdocs.render")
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

function M.install_async(slug, cb)
  return store.install_async(slug, cb)
end

function M.render_html(html, opts)
  return render.render_html(html, opts)
end

function M.bookmarks()
  return bookmarks
end

function M.entries(docs)
  docs = docs or store.installed_docs()
  return index.entries(docs)
end

function M.lookup(opts)
  opts = opts or {}
  local installed = store.installed_docs()
  if #installed == 0 then
    vim.notify("No DevDocs documents installed. Run :DevdocsInstall first.", vim.log.levels.WARN)
    return
  end

  local src_buf = vim.api.nvim_get_current_buf()

  local function run_for_docs(docs)
    local entries = index.entries(docs)
    pickers.pick_entries(entries, { prompt = "DevDocs lookup:" }, function(choice)
      if choice then
        viewer.render(choice)
      end
    end)
  end

  if opts.ask_docs then
    vim.ui.select(installed, {
      prompt = "Document for this buffer:",
      format_item = function(doc)
        return doc.slug
      end,
    }, function(choice)
      if choice then
        if vim.api.nvim_buf_is_valid(src_buf) then
          vim.b[src_buf].devdocs_current_docs = { choice.slug }
        end
        run_for_docs({ choice })
      end
    end)
    return
  end

  local docs = config.resolve_docs(src_buf, installed)
  run_for_docs(docs)
end

return M
