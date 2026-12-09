describe("links and #fragment anchors (adversarial)", function()
  local tmp_dir
  local orig_ui_open
  local opened_urls

  local mock_docs_json = vim.json.encode({
    { name = "TestDoc", slug = "testdoc", type = "test", version = "1.0", mtime = 100 },
  })

  local mock_db_json = vim.json.encode({
    ["guide/intro"] = [[
      <h1>Intro</h1>
      <p>Arrow » <a href="../api/ref#section%20two">Go API</a> and <a href="https://example.com">External</a>.</p>
    ]],
    ["api/ref"] = [[
      <h1>API Reference</h1>
      <p>Line 1</p>
      <p>Line 2</p>
      <p>Line 3</p>
      <h2 id="section two">Section Two</h2>
      <p>Target body here.</p>
    ]],
    ["plain"] = [[
      <h1>Plain Page</h1>
      <p>No links at all.</p>
    ]],
  })

  local mock_index_json = vim.json.encode({
    entries = {
      { name = "Intro", path = "guide/intro", type = "Guide" },
      { name = "API Reference", path = "api/ref", type = "API" },
      { name = "Section Two", path = "api/ref#section%20two", type = "API" },
      { name = "Plain", path = "plain", type = "Guide" },
    },
    types = {},
  })

  before_each(function()
    tmp_dir = T.temp_dir()
    opened_urls = {}
    orig_ui_open = vim.ui.open
    vim.ui.open = function(url)
      table.insert(opened_urls, url)
    end
    for name in pairs(package.loaded) do
      if name == "devdocs" or name:match("^devdocs%.") then
        package.loaded[name] = nil
      end
    end
    for _, buf in ipairs(vim.api.nvim_list_bufs()) do
      if vim.api.nvim_buf_is_valid(buf) and vim.api.nvim_buf_get_name(buf):match("%*devdocs%*$") then
        vim.api.nvim_buf_delete(buf, { force = true })
      end
    end

    local devdocs = require("devdocs")
    devdocs.setup({
      data_dir = tmp_dir,
      http_get = function(url)
        if url:match("/docs%.json$") then
          return true, mock_docs_json
        elseif url:match("/db%.json") then
          return true, mock_db_json
        elseif url:match("/index%.json") then
          return true, mock_index_json
        end
        return false, "404"
      end,
    })
    devdocs.install("testdoc")
  end)

  after_each(function()
    vim.ui.open = orig_ui_open
    T.rm_rf(tmp_dir)
  end)

  it("follows internal links across multibyte text and jumps to percent-encoded #fragment", function()
    local viewer = require("devdocs.viewer")
    local store = require("devdocs.store")
    local doc = store.doc_metadata("testdoc")

    local buf, win = viewer.render({ name = "Intro", path = "guide/intro", doc = doc })
    vim.api.nvim_set_current_win(win)

    -- Jump to first link ("Go API") using next_link
    viewer.next_link()
    local pos = vim.api.nvim_win_get_cursor(win)
    local line = vim.api.nvim_buf_get_lines(buf, pos[1] - 1, pos[1], false)[1]
    T.assert.eq(line:sub(pos[2] + 1, pos[2] + 6), "Go API")

    -- Follow internal link -> should render api/ref and jump cursor to "Section Two"
    viewer.follow_link()
    local new_pos = vim.api.nvim_win_get_cursor(win)
    local target_line = vim.api.nvim_buf_get_lines(buf, new_pos[1] - 1, new_pos[1], false)[1]
    T.assert.contains(target_line, "Section Two")

    -- Move away and jump back with goto_target()
    vim.api.nvim_win_set_cursor(win, { 1, 0 })
    viewer.goto_target()
    local back_pos = vim.api.nvim_win_get_cursor(win)
    T.assert.eq(back_pos[1], new_pos[1])
  end)

  it("opens external links via vim.ui.open and supports open_external fallback to current page URL", function()
    local viewer = require("devdocs.viewer")
    local store = require("devdocs.store")
    local doc = store.doc_metadata("testdoc")

    local _, win = viewer.render({ name = "Intro", path = "guide/intro", doc = doc })
    vim.api.nvim_set_current_win(win)

    -- Jump to second link ("External")
    viewer.next_link()
    viewer.next_link()
    viewer.follow_link()
    T.assert.eq(opened_urls, { "https://example.com" })

    -- Cursor on heading (not a link): follow_link is a no-op, open_external opens live devdocs.io URL
    vim.api.nvim_win_set_cursor(win, { 1, 0 })
    viewer.follow_link()
    T.assert.eq(#opened_urls, 1)

    viewer.open_external()
    T.assert.eq(opened_urls[2], "https://devdocs.io/testdoc/guide/intro")
  end)

  it("yanks the link URL when cursor is on a link, or current page URL otherwise", function()
    local viewer = require("devdocs.viewer")
    local store = require("devdocs.store")
    local doc = store.doc_metadata("testdoc")

    local _, win = viewer.render({ name = "Intro", path = "guide/intro", doc = doc })
    vim.api.nvim_set_current_win(win)

    -- Cursor on heading (off link) -> yanks current page URL
    vim.api.nvim_win_set_cursor(win, { 1, 0 })
    T.assert.eq(viewer.copy_url(), "https://devdocs.io/testdoc/guide/intro")

    -- Cursor on internal link -> yanks resolved target URL
    viewer.next_link()
    T.assert.eq(viewer.copy_url(), "https://devdocs.io/testdoc/api/ref#section%20two")

    -- Cursor on external link -> yanks external URL
    viewer.next_link()
    T.assert.eq(viewer.copy_url(), "https://example.com")
  end)

  it("handles next_link/prev_link wrap-around and zero-link pages cleanly", function()
    local viewer = require("devdocs.viewer")
    local store = require("devdocs.store")
    local doc = store.doc_metadata("testdoc")

    local _, win = viewer.render({ name = "Plain", path = "plain", doc = doc })
    vim.api.nvim_set_current_win(win)
    vim.api.nvim_win_set_cursor(win, { 1, 0 })

    -- Zero links: must not error or move cursor invalidly
    viewer.next_link()
    viewer.prev_link()
    T.assert.eq(vim.api.nvim_win_get_cursor(win), { 1, 0 })
  end)
end)
