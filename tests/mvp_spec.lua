describe("v0.1 end-to-end MVP (adversarial)", function()
  local tmp_dir
  local orig_ui_select
  local orig_notify
  local notifications

  local mock_docs_json = vim.json.encode({
    {
      name = "Lua",
      slug = "lua~5.4",
      type = "lua",
      version = "5.4",
      mtime = 1700000000,
    },
  })

  local mock_db_json = vim.json.encode({
    ["manual/table.insert"] = [[
      <h1>table.insert</h1>
      <style>.hidden { display: none; }</style>
      <script>alert("xss")</script>
      <p>Inserts element &lt;value&gt; at position &amp; shifts elements.</p>
    ]],
    ["manual/section 1/intro"] = [[
      <h1>Introduction</h1>
      <p>Lua 5.4 Reference Manual.</p>
    ]],
  })

  local mock_index_json = vim.json.encode({
    entries = {
      { name = "table.insert", path = "manual/table.insert", type = "Table Manipulation" },
      { name = "Introduction", path = "manual/section 1/intro", type = "Manual" },
    },
    types = {
      { name = "Table Manipulation", count = 1, slug = "table-manipulation" },
      { name = "Manual", count = 1, slug = "manual" },
    },
  })

  local function make_mock_fetcher(overrides)
    overrides = overrides or {}
    return function(url)
      if overrides[url] then
        return overrides[url]()
      end
      if url:match("/docs%.json$") then
        return true, mock_docs_json
      elseif url:match("/lua~5%.4/db%.json") then
        return true, mock_db_json
      elseif url:match("/lua~5%.4/index%.json") then
        return true, mock_index_json
      end
      return false, "404 Not Found: " .. url
    end
  end

  before_each(function()
    tmp_dir = T.temp_dir()
    orig_ui_select = vim.ui.select
    orig_notify = vim.notify
    notifications = {}
    vim.notify = function(msg, level)
      table.insert(notifications, { msg = msg, level = level })
    end
    -- Reset loaded modules for clean state
    for name in pairs(package.loaded) do
      if name == "devdocs" or name:match("^devdocs%.") then
        package.loaded[name] = nil
      end
    end
    -- Close any leftover *devdocs* buffer
    for _, buf in ipairs(vim.api.nvim_list_bufs()) do
      if vim.api.nvim_buf_is_valid(buf) and vim.api.nvim_buf_get_name(buf):match("%*devdocs%*$") then
        vim.api.nvim_buf_delete(buf, { force = true })
      end
    end
  end)

  after_each(function()
    vim.ui.select = orig_ui_select
    vim.notify = orig_notify
    T.rm_rf(tmp_dir)
  end)

  it("installs a docset with slash/space keys, looks up an entry, and renders readable text", function()
    local devdocs = require("devdocs")
    devdocs.setup({
      data_dir = tmp_dir,
      http_get = make_mock_fetcher(),
    })

    devdocs.install("lua~5.4")

    -- Verify installed doc is listed
    local installed = devdocs.installed_docs()
    T.assert.eq(#installed, 1)
    T.assert.eq(installed[1].slug, "lua~5.4")

    -- Mock vim.ui.select to pick "table.insert"
    local offered_items
    vim.ui.select = function(items, _opts, on_choice)
      offered_items = items
      for _, item in ipairs(items) do
        if item.name == "table.insert" then
          on_choice(item)
          return
        end
      end
      on_choice(nil)
    end

    devdocs.lookup()

    T.assert.truthy(offered_items and #offered_items == 2, "should offer both entries")

    -- Find the *devdocs* buffer
    local vbuf
    for _, buf in ipairs(vim.api.nvim_list_bufs()) do
      if vim.bo[buf].filetype == "devdocs" then
        vbuf = buf
        break
      end
    end
    T.assert.truthy(vbuf, "viewer buffer should be created with filetype=devdocs")
    T.assert.eq(vim.bo[vbuf].modifiable, false)
    T.assert.eq(vim.bo[vbuf].buftype, "nofile")

    local content = table.concat(vim.api.nvim_buf_get_lines(vbuf, 0, -1, false), "\n")
    T.assert.contains(content, "table.insert")
    T.assert.contains(content, "Inserts element <value> at position & shifts elements.")
    T.assert.falsy(content:find("<p>", 1, true), "raw HTML tags should be stripped")
    T.assert.falsy(content:find("alert", 1, true), "<script> contents must be suppressed")
    T.assert.falsy(content:find("display: none", 1, true), "<style> contents must be suppressed")
  end)

  it("rejects nonexistent slugs without creating stray directories", function()
    local devdocs = require("devdocs")
    devdocs.setup({
      data_dir = tmp_dir,
      http_get = make_mock_fetcher(),
    })

    T.assert.throws(function()
      devdocs.install("does-not-exist")
    end, "No such document")

    T.assert.eq(vim.fn.isdirectory(tmp_dir .. "/does-not-exist"), 0)
  end)

  it("does not clobber an existing installation when a reinstall fails mid-flight", function()
    local devdocs = require("devdocs")
    devdocs.setup({
      data_dir = tmp_dir,
      http_get = make_mock_fetcher(),
    })
    devdocs.install("lua~5.4")

    -- Now simulate corrupt JSON on reinstall
    devdocs.setup({
      data_dir = tmp_dir,
      http_get = make_mock_fetcher({
        ["https://documents.devdocs.io/lua~5.4/db.json?1700000000"] = function()
          return true, "{broken json!!!"
        end,
      }),
    })

    T.assert.throws(function()
      devdocs.install("lua~5.4")
    end)

    -- Existing install must still be intact
    local installed = devdocs.installed_docs()
    T.assert.eq(#installed, 1)
    T.assert.eq(installed[1].slug, "lua~5.4")
  end)

  it("handles lookup gracefully when no docsets are installed", function()
    local devdocs = require("devdocs")
    devdocs.setup({
      data_dir = tmp_dir,
      http_get = make_mock_fetcher(),
    })

    devdocs.lookup()
    T.assert.truthy(#notifications > 0, "should notify user when no docs installed")
  end)

  it("treats cancelled vim.ui.select as a clean no-op", function()
    local devdocs = require("devdocs")
    devdocs.setup({
      data_dir = tmp_dir,
      http_get = make_mock_fetcher(),
    })
    devdocs.install("lua~5.4")

    vim.ui.select = function(_items, _opts, on_choice)
      on_choice(nil)
    end

    devdocs.lookup()

    for _, buf in ipairs(vim.api.nvim_list_bufs()) do
      T.assert.neq(vim.bo[buf].filetype, "devdocs", "cancelled lookup should not open viewer")
    end
  end)

  it("recovers cleanly if the viewer buffer is externally wiped", function()
    local devdocs = require("devdocs")
    devdocs.setup({
      data_dir = tmp_dir,
      http_get = make_mock_fetcher(),
    })
    devdocs.install("lua~5.4")

    vim.ui.select = function(items, _opts, on_choice)
      on_choice(items[1])
    end

    devdocs.lookup()
    for _, buf in ipairs(vim.api.nvim_list_bufs()) do
      if vim.bo[buf].filetype == "devdocs" then
        vim.api.nvim_buf_delete(buf, { force = true })
      end
    end

    -- Second lookup must recreate buffer without error
    devdocs.lookup()
    local found = false
    for _, buf in ipairs(vim.api.nvim_list_bufs()) do
      if vim.bo[buf].filetype == "devdocs" then
        found = true
      end
    end
    T.assert.truthy(found)
  end)

  it("registers :DevdocsInstall and :DevdocsLookup user commands", function()
    vim.cmd("runtime plugin/devdocs.lua")
    T.assert.eq(vim.fn.exists(":DevdocsInstall"), 2)
    T.assert.eq(vim.fn.exists(":DevdocsLookup"), 2)
  end)
end)
