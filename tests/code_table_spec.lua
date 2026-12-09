describe("Tree-sitter code blocks, Unicode tables, and definition lists (adversarial)", function()
  local render

  before_each(function()
    for name in pairs(package.loaded) do
      if name:match("^devdocs%.render") then
        package.loaded[name] = nil
      end
    end
    render = require("devdocs.render")
  end)

  it("highlights <pre data-language='lua'> with Tree-sitter captures and DevdocsCodeBlock", function()
    local res = render.render_html(
      [[<pre data-language="lua">local x = 42
return x + 1</pre>]],
      { width = 80, fontify_code_blocks = true }
    )
    local text = table.concat(res.lines, "\n")
    T.assert.contains(text, "local x = 42")
    T.assert.contains(text, "return x + 1")

    local has_code_block = false
    local has_ts_hl = false
    for _, h in ipairs(res.highlights) do
      if h.hl_group == "DevdocsCodeBlock" then
        has_code_block = true
      elseif vim.startswith(h.hl_group, "@") then
        has_ts_hl = true
      end
      -- Every extmark must stay within valid byte bounds
      local line = res.lines[h.row + 1]
      T.assert.truthy(line ~= nil, "row out of bounds")
      T.assert.truthy(h.col >= 0 and h.end_col <= #line, "col out of bounds")
    end
    T.assert.truthy(has_code_block, "should apply DevdocsCodeBlock face")
    T.assert.truthy(has_ts_hl, "should apply Tree-sitter syntax highlight groups for lua")
  end)

  it("extracts language from nested <code class='language-lua'> and survives unknown/empty <pre>", function()
    local res1 = render.render_html(
      [[<pre><code class="language-lua">local ok = true</code></pre>]],
      { width = 80, fontify_code_blocks = true }
    )
    T.assert.eq(#res1.code_blocks, 1)
    T.assert.eq(res1.code_blocks[1].lang, "lua")

    -- Unknown language & empty <pre> must not error
    local res2 = render.render_html(
      [[<pre data-language="totally_fake_lang_999">hello</pre><pre data-language="lua"></pre>]],
      { width = 80, fontify_code_blocks = true }
    )
    T.assert.contains(table.concat(res2.lines, "\n"), "hello")
  end)

  it("respects fontify_code_blocks = false", function()
    local res = render.render_html(
      [[<pre data-language="lua">local x = 1</pre>]],
      { width = 80, fontify_code_blocks = false }
    )
    for _, h in ipairs(res.highlights) do
      T.assert.falsy(vim.startswith(h.hl_group, "@keyword"), "should not run TS highlights when disabled")
    end
  end)

  it("renders Unicode box-drawing tables with UTF-8 alignment and survives ragged rows", function()
    local res = render.render_html([[
      <table>
        <thead><tr><th>Key</th><th>Symbol</th><th>Note</th></tr></thead>
        <tbody>
          <tr><td>1</td><td>»</td><td>Arrow</td></tr>
          <tr><td>OnlyOne</td></tr>
          <tr><td></td><td>αβγ</td><td>Greek</td></tr>
        </tbody>
      </table>
    ]], { width = 80 })
    local text = table.concat(res.lines, "\n")
    T.assert.contains(text, "┌")
    T.assert.contains(text, "┼")
    T.assert.contains(text, "└")
    T.assert.contains(text, "OnlyOne")
    T.assert.contains(text, "αβγ")

    -- All border and row lines in the table must have identical display width!
    local table_widths = {}
    for _, line in ipairs(res.lines) do
      if line:find("│", 1, true) or line:find("┌", 1, true) or line:find("├", 1, true) or line:find("└", 1, true) then
        table.insert(table_widths, vim.fn.strdisplaywidth(line))
      end
    end
    T.assert.truthy(#table_widths >= 5, "expected top, header, sep, body, bottom lines")
    for _, w in ipairs(table_widths) do
      T.assert.eq(w, table_widths[1], "every table row must have identical display width")
    end
  end)

  it("preserves clickable <a> links and inline highlights inside <table> cells with exact UTF-8 byte offsets", function()
    local res = render.render_html([[
      <table>
        <tr><td>»</td><td><a href="expected/value">value</a> returns <code>T&amp;</code></td></tr>
        <tr><td>ok</td><td><a href="../header/expected">&lt;expected&gt;</a></td></tr>
      </table>
    ]], { width = 80 })

    T.assert.eq(#res.links, 2, "both links inside table cells must be preserved")

    local l1 = res.links[1]
    local line1 = res.lines[l1.row + 1]
    T.assert.eq(l1.href, "expected/value")
    T.assert.eq(line1:sub(l1.col + 1, l1.end_col), "value")

    local l2 = res.links[2]
    local line2 = res.lines[l2.row + 1]
    T.assert.eq(l2.href, "../header/expected")
    T.assert.eq(line2:sub(l2.col + 1, l2.end_col), "<expected>")

    local has_link_hl = false
    local has_raw_hl = false
    for _, h in ipairs(res.highlights) do
      if h.hl_group == "@markup.link" then
        has_link_hl = true
      elseif h.hl_group == "@markup.raw" then
        has_raw_hl = true
      end
    end
    T.assert.truthy(has_link_hl, "table links must be highlighted with @markup.link")
    T.assert.truthy(has_raw_hl, "inline <code> inside table cells must be highlighted with @markup.raw")
  end)

  it("renders definition lists <dl>/<dt>/<dd> with bold terms and indented definitions", function()
    local res = render.render_html([[
      <dl>
        <dt>alpha</dt>
        <dd>First letter</dd>
        <dt>beta</dt>
        <dd>Second letter</dd>
      </dl>
    ]], { width = 80 })
    local text = table.concat(res.lines, "\n")
    T.assert.contains(text, "alpha")
    T.assert.contains(text, "  First letter")
    T.assert.contains(text, "beta")
    T.assert.contains(text, "  Second letter")
  end)
end)
