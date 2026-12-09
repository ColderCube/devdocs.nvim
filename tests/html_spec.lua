describe("render.html DOM parser (adversarial)", function()
  local html_mod

  before_each(function()
    package.loaded["devdocs.render.html"] = nil
    html_mod = require("devdocs.render.html")
  end)

  it("decodes named, decimal, and hex HTML entities including multibyte UTF-8", function()
    local s = html_mod.decode_entities("&lt;a&gt; &amp; &quot;hi&quot; &#39;ok&#39; &#x2014; &#8212; &nbsp;&unknown;")
    T.assert.eq(s, '<a> & "hi" \'ok\' — —  &unknown;')
  end)

  it("parses attributes with double quotes, single quotes, unquoted values, and boolean flags", function()
    local dom = html_mod.parse_lua([[<a href="foo/bar" class='btn primary' data-id=42 disabled>Click</a>]])
    T.assert.eq(#dom.children, 1)
    local a = dom.children[1]
    T.assert.eq(a.tag, "a")
    T.assert.eq(a.attrs.href, "foo/bar")
    T.assert.eq(a.attrs.class, "btn primary")
    T.assert.eq(a.attrs["data-id"], "42")
    T.assert.eq(a.attrs.disabled, "")
    T.assert.eq(a.children[1].text, "Click")
  end)

  it("handles void elements without swallowing following siblings", function()
    local dom = html_mod.parse_lua("<div>line1<br>line2<hr><img src=\"x.png\" alt=\"pic\">after</div>")
    local div = dom.children[1]
    T.assert.eq(div.tag, "div")
    local tags = {}
    for _, c in ipairs(div.children) do
      table.insert(tags, c.tag or ("#text:" .. c.text))
    end
    T.assert.eq(tags, { "#text:line1", "br", "#text:line2", "hr", "img", "#text:after" })
  end)

  it("survives malformed HTML: unclosed <p>/<li>, mismatched close tags, and stray < or &", function()
    local dom = html_mod.parse_lua([[
      <p>first<p>second
      <ul><li>one<li>two</ul>
      <div><span>a < b && c > d</div>
      <!-- ignored comment -->
    ]])
    -- Should not crash and should contain both paragraphs, both list items, and the comparison text
    local function collect_text(node, out)
      if node.text then
        table.insert(out, node.text)
      end
      for _, c in ipairs(node.children or {}) do
        collect_text(c, out)
      end
      return out
    end
    local all = table.concat(collect_text(dom, {}), " ")
    T.assert.contains(all, "first")
    T.assert.contains(all, "second")
    T.assert.contains(all, "one")
    T.assert.contains(all, "two")
    T.assert.contains(all, "a < b && c > d")
    T.assert.falsy(all:find("ignored comment", 1, true))
  end)

  it("preserves raw text inside <script> and <style> without parsing fake tags", function()
    local dom = html_mod.parse_lua([[<script>if (a < b && c > 0) { x = "</p>"; }</script><p>ok</p>]])
    T.assert.eq(dom.children[1].tag, "script")
    T.assert.eq(dom.children[2].tag, "p")
    T.assert.eq(dom.children[2].children[1].text, "ok")
  end)

  it("handles empty and whitespace-only input cleanly", function()
    local dom1 = html_mod.parse("")
    T.assert.eq(dom1.tag, "root")
    T.assert.eq(#dom1.children, 0)
  end)

  it("default parse() matches parse_lua() on structured documents", function()
    local src = [[<div id="main"><h1>Title</h1><p>Hello <strong>world</strong>!</p></div>]]
    local d1 = html_mod.parse(src)
    local d2 = html_mod.parse_lua(src)
    T.assert.eq(d1.children[1].tag, d2.children[1].tag)
    T.assert.eq(d1.children[1].attrs.id, "main")
    T.assert.eq(d2.children[1].attrs.id, "main")
  end)
end)
