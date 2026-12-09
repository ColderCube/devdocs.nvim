describe("devdocs.path (adversarial)", function()
  local path

  before_each(function()
    package.loaded["devdocs.path"] = nil
    path = require("devdocs.path")
  end)

  it("splits file and fragment including multiple # and empty fragments", function()
    T.assert.eq(path.file("a/b#sec"), "a/b")
    T.assert.eq(path.fragment("a/b#sec"), "sec")

    T.assert.eq(path.file("a/b#first#second"), "a/b")
    T.assert.eq(path.fragment("a/b#first#second"), "first#second")

    T.assert.eq(path.file("a/b#"), "a/b")
    T.assert.eq(path.fragment("a/b#"), nil)

    T.assert.eq(path.file("a/b"), "a/b")
    T.assert.eq(path.fragment("a/b"), nil)

    T.assert.eq(path.file("#only"), "")
    T.assert.eq(path.fragment("#only"), "only")
  end)

  it("expands relative, root, and fragment links while clamping ../ traversal", function()
    T.assert.eq(path.expand("#new", "a/b/c#old"), "a/b/c#new")
    T.assert.eq(path.expand("/root/page", "a/b/c"), "root/page")
    T.assert.eq(path.expand("./sib#x", "a/b/c"), "a/b/sib#x")
    T.assert.eq(path.expand("../up/page", "a/b/c"), "a/up/page")
    T.assert.eq(path.expand("sibling", "a/b/c"), "a/b/sibling")
    T.assert.eq(path.expand("sibling", "top"), "sibling")
    -- Adversarial traversal above root must clamp cleanly
    T.assert.eq(path.expand("../../../../etc/passwd", "a/b"), "etc/passwd")
  end)

  it("distinguishes internal links from external schemes and protocol-relative URLs", function()
    T.assert.truthy(path.is_internal("foo/bar"))
    T.assert.truthy(path.is_internal("../foo#bar"))
    T.assert.truthy(path.is_internal("#local"))
    T.assert.truthy(path.is_internal("/abs/path"))

    T.assert.falsy(path.is_internal("https://example.com"))
    T.assert.falsy(path.is_internal("http://example.com/a"))
    T.assert.falsy(path.is_internal("mailto:user@example.com"))
    T.assert.falsy(path.is_internal("javascript:void(0)"))
    T.assert.falsy(path.is_internal("data:text/plain,hi"))
    T.assert.falsy(path.is_internal("//cdn.example.com/lib.js"))
  end)

  it("round-trips hex encoding/decoding and survives malformed % sequences", function()
    local original = "manual/section 1/table.insert (v5.4)"
    local enc = path.hex_encode(original)
    T.assert.falsy(enc:find("/", 1, true))
    T.assert.falsy(enc:find(" ", 1, true))
    T.assert.eq(path.hex_decode(enc), original)
    -- Malformed percent escape must not crash
    T.assert.eq(path.hex_decode("100%ZZok"), "100%ZZok")
  end)
end)
