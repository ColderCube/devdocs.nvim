describe("render layout engine (adversarial)", function()
  local render

  before_each(function()
    for name in pairs(package.loaded) do
      if name:match("^devdocs%.render") then
        package.loaded[name] = nil
      end
    end
    render = require("devdocs.render")
  end)

  local function find_hl(res, group)
    local out = {}
    for _, h in ipairs(res.highlights) do
      if h.hl_group == group then
        table.insert(out, h)
      end
    end
    return out
  end

  it("renders headings h1-h6 with @markup.heading.N highlights", function()
    local res = render.render_html("<h1>Main</h1><h2>Sub</h2><p>Body text.</p>", { width = 80 })
    local text = table.concat(res.lines, "\n")
    T.assert.contains(text, "Main")
    T.assert.contains(text, "Sub")
    T.assert.contains(text, "Body text.")
    T.assert.truthy(#find_hl(res, "@markup.heading.1") >= 1)
    T.assert.truthy(#find_hl(res, "@markup.heading.2") >= 1)
  end)

  it("computes exact byte-indexed extmark columns after multibyte UTF-8 characters", function()
    local res = render.render_html("<p>Arrow » — <strong>bold</strong> and <code>fn()</code></p>", { width = 80 })
    local strong_hls = find_hl(res, "@markup.strong")
    local raw_hls = find_hl(res, "@markup.raw")
    T.assert.eq(#strong_hls, 1)
    T.assert.eq(#raw_hls, 1)

    local s = strong_hls[1]
    local line = res.lines[s.row + 1]
    T.assert.eq(line:sub(s.col + 1, s.end_col), "bold")

    local r = raw_hls[1]
    local rline = res.lines[r.row + 1]
    T.assert.eq(rline:sub(r.col + 1, r.end_col), "fn()")
  end)

  it("renders nested unordered and ordered lists with indentation", function()
    local res = render.render_html([[
      <ul>
        <li>Alpha<ul><li>Nested</li></ul></li>
        <li>Beta</li>
      </ul>
      <ol>
        <li>First</li>
        <li>Second</li>
      </ol>
    ]], { width = 80 })
    local text = table.concat(res.lines, "\n")
    T.assert.contains(text, "• Alpha")
    T.assert.contains(text, "◦ Nested")
    T.assert.contains(text, "• Beta")
    T.assert.contains(text, "1. First")
    T.assert.contains(text, "2. Second")
  end)

  it("renders blockquotes, horizontal rules, and <br> breaks", function()
    local res = render.render_html("<blockquote><p>Quoted<br>line</p></blockquote><hr><p>After</p>", { width = 40 })
    local text = table.concat(res.lines, "\n")
    T.assert.contains(text, "│ Quoted")
    T.assert.contains(text, "│ line")
    T.assert.contains(text, "────")
    T.assert.contains(text, "After")
    T.assert.truthy(#find_hl(res, "@markup.quote") >= 1)
  end)

  it("wraps long paragraphs to width while keeping all highlight bounds valid", function()
    local res = render.render_html(
      "<p>This is a fairly long paragraph with <strong>emphasized words</strong> that must wrap cleanly across multiple lines without overflowing.</p>",
      { width = 32 }
    )
    T.assert.truthy(#res.lines >= 3, "should wrap into multiple lines")
    for _, line in ipairs(res.lines) do
      T.assert.truthy(vim.fn.strdisplaywidth(line) <= 36, "line should respect wrap width: " .. line)
    end
    for _, h in ipairs(res.highlights) do
      local line = res.lines[h.row + 1]
      T.assert.truthy(line ~= nil, "highlight row out of range")
      T.assert.truthy(h.col >= 0 and h.end_col <= #line, string.format("highlight out of byte bounds: %d..%d vs %d", h.col, h.end_col, #line))
    end
  end)

  it("suppresses <script>, <style>, and <noscript> content completely", function()
    local res = render.render_html("<style>body{color:red}</style><script>boom()</script><p>Clean</p>", { width = 80 })
    local text = table.concat(res.lines, "\n")
    T.assert.eq(vim.trim(text), "Clean")
  end)

  it("applies real extmarks to a Neovim buffer via render_to_buf", function()
    local buf = vim.api.nvim_create_buf(false, true)
    render.render_html_to_buf(buf, "<h1>Hello</h1><p><em>world</em></p>", { width = 80 })
    local ns = render.namespace
    local marks = vim.api.nvim_buf_get_extmarks(buf, ns, 0, -1, { details = true })
    T.assert.truthy(#marks >= 2, "expected extmarks for heading and emphasis")
    vim.api.nvim_buf_delete(buf, { force = true })
  end)
end)
