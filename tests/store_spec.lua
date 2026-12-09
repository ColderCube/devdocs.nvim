describe("devdocs.store mpack, async, update, delete (adversarial)", function()
  local tmp_dir
  local remote_mtime

  local function make_fetcher()
    return function(url)
      if url:match("/docs%.json$") then
        return true, vim.json.encode({
          { name = "Lua", slug = "lua~5.4", type = "lua", version = "5.4", mtime = remote_mtime },
        })
      elseif url:match("/lua~5%.4/db%.json") then
        return true, vim.json.encode({
          ["intro"] = "<h1>Lua " .. tostring(remote_mtime) .. "</h1>",
        })
      elseif url:match("/lua~5%.4/index%.json") then
        return true, vim.json.encode({
          entries = { { name = "Intro", path = "intro", type = "Manual" } },
          types = {},
        })
      end
      return false, "404"
    end
  end

  before_each(function()
    tmp_dir = T.temp_dir()
    remote_mtime = 1000
    for name in pairs(package.loaded) do
      if name == "devdocs" or name:match("^devdocs%.") then
        package.loaded[name] = nil
      end
    end
    require("devdocs").setup({
      data_dir = tmp_dir,
      http_get = make_fetcher(),
    })
  end)

  after_each(function()
    pcall(function() require("devdocs.cache").invalidate() end)
    T.rm_rf(tmp_dir)
  end)

  it("persists index.mpack and metadata.mpack and surfaces corrupt/outdated metadata", function()
    local store = require("devdocs.store")
    store.install("lua~5.4")

    T.assert.eq(vim.fn.filereadable(tmp_dir .. "/lua~5.4/index.mpack"), 1)
    T.assert.eq(vim.fn.filereadable(tmp_dir .. "/lua~5.4/metadata.mpack"), 1)

    -- Write old format version (0) -> doc_metadata errors with update hint & outdated_docs flags it
    local old_meta = vim.mpack.encode({ version = 0, doc = { slug = "lua~5.4", mtime = 1000 } })
    local fd = assert(vim.uv.fs_open(tmp_dir .. "/lua~5.4/metadata.mpack", "w", 420))
    vim.uv.fs_write(fd, old_meta, 0)
    vim.uv.fs_close(fd)

    T.assert.throws(function()
      store.doc_metadata("lua~5.4")
    end, "DevdocsUpdateAll")

    local outdated = store.outdated_docs()
    T.assert.eq(#outdated, 1)
    T.assert.eq(outdated[1].slug, "lua~5.4")
  end)

  it("deletes installed docsets safely and blocks path-traversal slugs", function()
    local store = require("devdocs.store")
    store.install("lua~5.4")
    T.assert.eq(#store.installed_docs(), 1)

    -- Adversarial path traversal must be rejected
    T.assert.throws(function()
      store.delete("../outside")
    end, "Invalid")

    store.delete("lua~5.4")
    T.assert.eq(#store.installed_docs(), 0)
    T.assert.eq(vim.fn.isdirectory(tmp_dir .. "/lua~5.4"), 0)

    -- Deleting again errors cleanly
    T.assert.throws(function()
      store.delete("lua~5.4")
    end, "not installed")
  end)

  it("updates outdated docsets when remote mtime increases", function()
    local store = require("devdocs.store")
    store.install("lua~5.4")
    T.assert.eq(#store.outdated_docs(), 0)

    remote_mtime = 2000
    require("devdocs.cache").invalidate("available_docs")

    local outdated = store.outdated_docs()
    T.assert.eq(#outdated, 1)
    T.assert.eq(outdated[1].mtime, 2000)

    local updated = store.update_all({ confirm = false })
    T.assert.eq(#updated, 1)
    T.assert.eq(store.doc_metadata("lua~5.4").mtime, 2000)
    T.assert.contains(store.read_page("lua~5.4", "intro"), "2000")
  end)

  it("supports async install_async with callback", function()
    local store = require("devdocs.store")
    local done = false
    local got_doc, got_err

    store.install_async("lua~5.4", function(err, doc)
      got_err = err
      got_doc = doc
      done = true
    end)

    T.wait_until(function() return done end, 2000)
    T.assert.falsy(got_err)
    T.assert.eq(got_doc.slug, "lua~5.4")
    T.assert.eq(#store.installed_docs(), 1)
  end)

  it("registers :DevdocsUpdateAll and :DevdocsDelete commands", function()
    vim.g.loaded_devdocs = nil
    vim.cmd("runtime plugin/devdocs.lua")
    T.assert.eq(vim.fn.exists(":DevdocsUpdateAll"), 2)
    T.assert.eq(vim.fn.exists(":DevdocsDelete"), 2)
  end)
end)
