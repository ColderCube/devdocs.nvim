describe("viewer navigation, winbar, history, and Neovim keymaps (adversarial)", function()
  local tmp_dir
  local orig_notify
  local orig_ui_select
  local orig_ui_open
  local notifications
  local opened_urls

  local mock_docs_json = vim.json.encode({
    { name = "NavDoc", slug = "navdoc", type = "nav", version = "2.0", mtime = 200 },
  })

  local mock_db_json = vim.json.encode({
    ["p1"] = [[<h1>Page One 100%</h1><p>Intro</p><h2>Sub A</h2><p>Body A</p><h2>Sub B</h2><p>Body B</p>]],
    ["p2"] = [[<h1>Page Two</h1><p>Middle</p>]],
    ["p3"] = [[<h1>Page Three</h1><p>End</p>]],
  })

  local mock_index_json = vim.json.encode({
    entries = {
      { name = "Page One 100%", path = "p1", type = "Guide" },
      { name = "Page Two", path = "p2", type = "Guide" },
      { name = "Page Three", path = "p3", type = "Guide" },
    },
    types = {},
  })

  before_each(function()
    tmp_dir = T.temp_dir()
    notifications = {}
    opened_urls = {}
    orig_notify = vim.notify
    orig_ui_select = vim.ui.select
    orig_ui_open = vim.ui.open
    vim.notify = function(msg, level)
      table.insert(notifications, { msg = msg, level = level })
    end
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
    devdocs.install("navdoc")
  end)

  after_each(function()
    vim.notify = orig_notify
    vim.ui.select = orig_ui_select
    vim.ui.open = orig_ui_open
    T.rm_rf(tmp_dir)
  end)

  it("navigates history back/forward, clears forward_stack on new branch, and handles empty bounds", function()
    local devdocs = require("devdocs")
    local viewer = require("devdocs.viewer")

    local buf, win = devdocs.open("navdoc", "p1")
    vim.api.nvim_set_current_win(win)
    devdocs.open("navdoc", "p2")
    devdocs.open("navdoc", "p3")

    -- Go back p3 -> p2 -> p1
    viewer.go_back()
    T.assert.eq(viewer.current_entry(buf).path, "p2")
    viewer.go_back()
    T.assert.eq(viewer.current_entry(buf).path, "p1")

    -- Boundary: back at oldest entry must warn, not error
    local prev_n = #notifications
    viewer.go_back()
    T.assert.eq(viewer.current_entry(buf).path, "p1")
    T.assert.truthy(#notifications > prev_n)

    -- Forward p1 -> p2
    viewer.go_forward()
    T.assert.eq(viewer.current_entry(buf).path, "p2")

    -- Branching to p1 clears forward_stack (p3 is gone)
    devdocs.open("navdoc", "p1")
    local before_fwd = #notifications
    viewer.go_forward()
    T.assert.eq(viewer.current_entry(buf).path, "p1")
    T.assert.truthy(#notifications > before_fwd)
  end)

  it("steps through entries and pages and respects first/last bounds", function()
    local devdocs = require("devdocs")
    local viewer = require("devdocs.viewer")

    local buf, win = devdocs.open("navdoc", "p1")
    vim.api.nvim_set_current_win(win)

    viewer.next_entry(1)
    T.assert.eq(viewer.current_entry(buf).path, "p2")
    viewer.next_entry(1)
    T.assert.eq(viewer.current_entry(buf).path, "p3")
    -- Past end: stays on p3
    viewer.next_entry(1)
    T.assert.eq(viewer.current_entry(buf).path, "p3")

    viewer.prev_entry(2)
    T.assert.eq(viewer.current_entry(buf).path, "p1")

    viewer.last_page()
    T.assert.eq(viewer.current_entry(buf).path, "p3")
    viewer.prev_page(1)
    T.assert.eq(viewer.current_entry(buf).path, "p2")
    viewer.first_page()
    T.assert.eq(viewer.current_entry(buf).path, "p1")
  end)

  it("jumps between headings with next_section/prev_section and outline()", function()
    local devdocs = require("devdocs")
    local viewer = require("devdocs.viewer")

    local buf, win = devdocs.open("navdoc", "p1")
    vim.api.nvim_set_current_win(win)
    vim.api.nvim_win_set_cursor(win, { 1, 0 })

    viewer.next_section()
    local line_a = vim.api.nvim_buf_get_lines(buf, vim.api.nvim_win_get_cursor(win)[1] - 1, vim.api.nvim_win_get_cursor(win)[1], false)[1]
    T.assert.contains(line_a, "Sub A")

    viewer.next_section()
    local line_b = vim.api.nvim_buf_get_lines(buf, vim.api.nvim_win_get_cursor(win)[1] - 1, vim.api.nvim_win_get_cursor(win)[1], false)[1]
    T.assert.contains(line_b, "Sub B")

    viewer.prev_section()
    local back_a = vim.api.nvim_buf_get_lines(buf, vim.api.nvim_win_get_cursor(win)[1] - 1, vim.api.nvim_win_get_cursor(win)[1], false)[1]
    T.assert.contains(back_a, "Sub A")

    -- outline() offers headings and jumps to chosen one
    vim.ui.select = function(items, _opts, on_choice)
      on_choice(items[#items])
    end
    viewer.outline()
    local chosen = vim.api.nvim_buf_get_lines(buf, vim.api.nvim_win_get_cursor(win)[1] - 1, vim.api.nvim_win_get_cursor(win)[1], false)[1]
    T.assert.contains(chosen, "Sub B")
  end)

  it("sets escaped winbar breadcrumbs and yanks URL with copy_url()", function()
    local devdocs = require("devdocs")
    local viewer = require("devdocs.viewer")

    local _, win = devdocs.open("navdoc", "p1")
    vim.api.nvim_set_current_win(win)

    -- % in "Page One 100%" must be escaped as %% in winbar
    T.assert.contains(vim.wo[win].winbar, "NavDoc 2.0 » Guide » Page One 100%%")

    viewer.copy_url()
    T.assert.eq(vim.fn.getreg('"'), "https://devdocs.io/navdoc/p1")
  end)

  it("sets idiomatic Neovim keymaps and NEVER clobbers core Vim motions", function()
    local devdocs = require("devdocs")
    local buf, win = devdocs.open("navdoc", "p1")
    vim.api.nvim_set_current_win(win)

    local maps = {}
    for _, m in ipairs(vim.api.nvim_buf_get_keymap(buf, "n")) do
      maps[m.lhs] = m
    end

    -- Required idiomatic bindings
    for _, lhs in ipairs({ "<CR>", "<C-]>", "L", "gx", "<C-T>", "<BS>", "H", "<Tab>", "<S-Tab>", "]]", "[[", "]e", "[e", "]p", "[p", "[P", "]P", "gO", "g.", "gy", "gs", "gp", "gd", "q" }) do
      T.assert.truthy(maps[lhs], "expected buffer keymap: " .. lhs)
    end
    T.assert.contains(maps["H"].desc, "back")
    T.assert.contains(maps["L"].desc, "follow link")

    -- Adversarial contract: core Vim motions & search MUST NOT be overridden
    for _, forbidden in ipairs({ "h", "j", "k", "l", "w", "b", "e", "n", "N", "/", "y", "v" }) do
      T.assert.falsy(maps[forbidden], "core Vim motion must NOT be overridden: " .. forbidden)
    end
  end)

  it("supports devdocs.search() and registers :DevdocsPeruse, :DevdocsOpen, :DevdocsSearch", function()
    vim.g.loaded_devdocs = nil
    vim.cmd("runtime plugin/devdocs.lua")
    T.assert.eq(vim.fn.exists(":DevdocsPeruse"), 2)
    T.assert.eq(vim.fn.exists(":DevdocsOpen"), 2)
    T.assert.eq(vim.fn.exists(":DevdocsSearch"), 2)

    local devdocs = require("devdocs")
    devdocs.search("table insert")
    T.assert.eq(opened_urls, { "https://devdocs.io/#q=table%20insert" })
  end)
end)
