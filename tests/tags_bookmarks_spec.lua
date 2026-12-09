describe("extensible tag renderers & bookmarks (adversarial)", function()
  local tmp_dir

  before_each(function()
    tmp_dir = T.temp_dir()
    for name in pairs(package.loaded) do
      if name == "devdocs" or name:match("^devdocs%.") then
        package.loaded[name] = nil
      end
    end
    require("devdocs").setup({ data_dir = tmp_dir })
  end)

  after_each(function()
    T.rm_rf(tmp_dir)
  end)

  it("applies built-in clojure var-type and sphinx classifier workarounds with word-boundary precision", function()
    local render = require("devdocs.render")

    local clj = render.render_html(
      [[<p>defn<span id="var-type">macro</span> and <span>plain</span></p>]],
      { width = 80, doc = { slug = "clojure~1.11", type = "clojure" } }
    )
    T.assert.contains(table.concat(clj.lines, "\n"), "defn [macro] and plain")

    local sph = render.render_html(
      [[<p>arg<span class="type classifier">int</span> and <span class="my-classifier">other</span></p>]],
      { width = 80, doc = { slug = "python~3.12", type = "sphinx" } }
    )
    local sph_text = table.concat(sph.lines, "\n")
    T.assert.contains(sph_text, "arg: int")
    T.assert.falsy(sph_text:find(": other", 1, true), "must NOT match partial class name my-classifier")
  end)

  it("extracts <math><semantics><annotation> cleanly and falls back when annotation is absent", function()
    local render = require("devdocs.render")

    local r1 = render.render_html(
      [[<p>Formula: <math><semantics><mrow><mi>x</mi></mrow><annotation encoding="application/x-tex">x^2 + 1</annotation></semantics></math></p>]],
      { width = 80 }
    )
    T.assert.contains(table.concat(r1.lines, "\n"), "Formula: x^2 + 1")

    local r2 = render.render_html(
      [[<p>Simple: <math><mi>y</mi></math></p>]],
      { width = 80 }
    )
    T.assert.contains(table.concat(r2.lines, "\n"), "Simple: y")
  end)

  it("honors user rendering_functions precedence: slug > doc.type > wildcard '*'", function()
    require("devdocs").setup({
      data_dir = tmp_dir,
      rendering_functions = {
        ["*"] = {
          mark = function(node, ctx, walk)
            ctx.emit_text("[*:")
            for _, c in ipairs(node.children or {}) do walk(c) end
            ctx.emit_text("]")
          end,
        },
        customtype = {
          mark = function(node, ctx, walk)
            ctx.emit_text("[type:")
            for _, c in ipairs(node.children or {}) do walk(c) end
            ctx.emit_text("]")
          end,
        },
        ["myslug~1"] = {
          mark = function(node, ctx, walk)
            ctx.emit_text("[slug:")
            for _, c in ipairs(node.children or {}) do walk(c) end
            ctx.emit_text("]")
          end,
        },
      },
    })

    local render = require("devdocs.render")
    local r_slug = render.render_html("<p><mark>hi</mark></p>", { doc = { slug = "myslug~1", type = "customtype" } })
    local r_type = render.render_html("<p><mark>hi</mark></p>", { doc = { slug = "other", type = "customtype" } })
    local r_wild = render.render_html("<p><mark>hi</mark></p>", { doc = { slug = "other", type = "other" } })

    T.assert.contains(table.concat(r_slug.lines, "\n"), "[slug:hi]")
    T.assert.contains(table.concat(r_type.lines, "\n"), "[type:hi]")
    T.assert.contains(table.concat(r_wild.lines, "\n"), "[*:hi]")
  end)

  it("persists, deduplicates, deletes bookmarks and survives corrupt bookmark file", function()
    local bookmarks = require("devdocs.bookmarks")
    T.assert.eq(bookmarks.list(), {})

    local entry = {
      name = "table.insert",
      path = "manual/table.insert",
      fragment = "sec1",
      doc = { name = "Lua", slug = "lua~5.4", version = "5.4" },
    }
    bookmarks.add(entry)
    bookmarks.add(entry) -- duplicate must not create two records
    T.assert.eq(#bookmarks.list(), 1)
    T.assert.eq(bookmarks.list()[1].slug, "lua~5.4")

    bookmarks.remove("lua~5.4", "manual/table.insert", "sec1")
    T.assert.eq(#bookmarks.list(), 0)

    -- Corrupt file must degrade cleanly to empty list
    local fd = assert(vim.uv.fs_open(tmp_dir .. "/bookmarks.mpack", "w", 420))
    vim.uv.fs_write(fd, "\xff\xfe\xfdcorrupt", 0)
    vim.uv.fs_close(fd)
    T.assert.eq(bookmarks.list(), {})

    vim.g.loaded_devdocs = nil
    vim.cmd("runtime plugin/devdocs.lua")
    T.assert.eq(vim.fn.exists(":DevdocsBookmark"), 2)
  end)
end)
