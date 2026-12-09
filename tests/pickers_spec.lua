describe("devdocs.pickers & public library API (adversarial)", function()
  local tmp_dir
  local saved_loaded

  before_each(function()
    tmp_dir = T.temp_dir()
    saved_loaded = {
      ["snacks.picker"] = package.loaded["snacks.picker"],
      ["fzf-lua"] = package.loaded["fzf-lua"],
      ["telescope.pickers"] = package.loaded["telescope.pickers"],
    }
    package.loaded["snacks.picker"] = nil
    package.loaded["fzf-lua"] = nil
    package.loaded["telescope.pickers"] = nil

    for name in pairs(package.loaded) do
      if name == "devdocs" or name:match("^devdocs%.") then
        package.loaded[name] = nil
      end
    end
    require("devdocs").setup({ data_dir = tmp_dir, picker = "auto" })
  end)

  after_each(function()
    for k, v in pairs(saved_loaded) do
      package.loaded[k] = v
    end
    T.rm_rf(tmp_dir)
  end)

  it("auto-detects snacks > fzf-lua > telescope > select and falls back safely when missing", function()
    local config = require("devdocs.config")
    local pickers = require("devdocs.pickers")

    -- None installed -> select
    T.assert.eq(pickers.resolve(), "select")

    -- Telescope installed -> telescope
    package.loaded["telescope.pickers"] = {}
    T.assert.eq(pickers.resolve(), "telescope")

    -- fzf-lua beats telescope
    package.loaded["fzf-lua"] = {}
    T.assert.eq(pickers.resolve(), "fzf-lua")

    -- snacks beats fzf-lua
    package.loaded["snacks.picker"] = {}
    T.assert.eq(pickers.resolve(), "snacks")

    -- Explicit picker = "select" overrides auto-detection
    config.setup({ data_dir = tmp_dir, picker = "select" })
    T.assert.eq(pickers.resolve(), "select")

    -- Adversarial: explicit picker that is NOT installed falls back to "select"
    package.loaded["snacks.picker"] = nil
    config.setup({ data_dir = tmp_dir, picker = "snacks" })
    T.assert.eq(pickers.resolve(), "select")
  end)

  it("dispatches to snacks.picker adapter when available", function()
    local called_opts
    package.loaded["snacks.picker"] = {
      pick = function(opts)
        called_opts = opts
      end,
    }
    local pickers = require("devdocs.pickers")
    local entries = {
      { display = "table.insert", name = "table.insert", path = "manual/ti", annotation = "Lua 5.4 » Table", doc = { slug = "lua~5.4" } },
    }
    local chosen
    pickers.pick_entries(entries, { prompt = "Lookup" }, function(item)
      chosen = item
    end)

    T.assert.truthy(called_opts, "snacks.picker.pick should be called")
    T.assert.eq(#called_opts.items, 1)
    -- Simulate confirm
    local fake_picker = { close = function() end }
    called_opts.confirm(fake_picker, called_opts.items[1])
    T.assert.eq(chosen.name, "table.insert")
  end)

  it("dispatches to fzf-lua adapter when available", function()
    local received_lines, received_opts
    package.loaded["fzf-lua"] = {
      fzf_exec = function(lines, opts)
        received_lines = lines
        received_opts = opts
      end,
    }
    local pickers = require("devdocs.pickers")
    local entries = {
      { display = "print", name = "print", path = "manual/print", annotation = "Lua 5.4", doc = { slug = "lua~5.4" } },
    }
    local chosen
    pickers.pick_entries(entries, { prompt = "Lookup" }, function(item)
      chosen = item
    end)

    T.assert.truthy(received_lines and #received_lines == 1)
    received_opts.actions.default({ received_lines[1] })
    T.assert.eq(chosen.name, "print")
  end)

  it("exposes render_html and render_entry_to_buf on public API for live previews", function()
    local devdocs = require("devdocs")
    local res = devdocs.render_html("<h1>Preview</h1><p>Works</p>", { width = 60 })
    T.assert.contains(table.concat(res.lines, "\n"), "Preview")

    devdocs.setup({
      data_dir = tmp_dir,
      http_get = function(url)
        if url:match("/docs%.json$") then
          return true, vim.json.encode({ { name = "Lua", slug = "lua~5.4", type = "lua", version = "5.4", mtime = 1 } })
        elseif url:match("/db%.json") then
          return true, vim.json.encode({ ["p"] = "<h1 id='top'>Hi</h1><p>Body</p>" })
        elseif url:match("/index%.json") then
          return true, vim.json.encode({ entries = { { name = "Hi", path = "p#top", type = "Doc" } }, types = {} })
        end
        return false, "404"
      end,
    })
    devdocs.install("lua~5.4")

    local buf = vim.api.nvim_create_buf(false, true)
    local entry = devdocs.entries()[1]
    local preview = require("devdocs.render").render_entry_to_buf(buf, entry, { width = 60 })
    T.assert.truthy(preview.targets.top >= 1)
    T.assert.contains(table.concat(vim.api.nvim_buf_get_lines(buf, 0, -1, false), "\n"), "Body")
    vim.api.nvim_buf_delete(buf, { force = true })
  end)
end)
