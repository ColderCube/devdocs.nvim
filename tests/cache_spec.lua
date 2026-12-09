describe("devdocs.cache (adversarial)", function()
  local cache

  before_each(function()
    for name in pairs(package.loaded) do
      if name == "devdocs.cache" or name == "devdocs.config" then
        package.loaded[name] = nil
      end
    end
    require("devdocs.config").setup({ cache_timeout = 0.06 })
    cache = require("devdocs.cache")
  end)

  after_each(function()
    cache.invalidate()
  end)

  it("memoizes values, expires after TTL, and never caches thrown errors", function()
    local calls = 0
    local v1 = cache.get_or_compute("k1", function()
      calls = calls + 1
      return { n = calls }
    end)
    local v2 = cache.get_or_compute("k1", function()
      calls = calls + 1
      return { n = calls }
    end)
    T.assert.eq(calls, 1)
    T.assert.eq(v1, v2)

    -- Wait past 60ms TTL
    vim.wait(120, function() return false end, 10)
    local v3 = cache.get_or_compute("k1", function()
      calls = calls + 1
      return { n = calls }
    end)
    T.assert.eq(calls, 2)
    T.assert.eq(v3.n, 2)

    -- Thrown errors must NOT be cached
    T.assert.throws(function()
      cache.get_or_compute("err_key", function()
        error("boom")
      end)
    end, "boom")
    local recovered = cache.get_or_compute("err_key", function()
      return "ok"
    end)
    T.assert.eq(recovered, "ok")
  end)

  it("invalidates by prefix without evicting unrelated keys", function()
    local c1, c2 = 0, 0
    cache.get_or_compute("index:lua", function() c1 = c1 + 1; return "lua" end)
    cache.get_or_compute("available_docs", function() c2 = c2 + 1; return "avail" end)

    cache.invalidate("index:")

    cache.get_or_compute("index:lua", function() c1 = c1 + 1; return "lua2" end)
    cache.get_or_compute("available_docs", function() c2 = c2 + 1; return "avail2" end)

    T.assert.eq(c1, 2, "index:lua should have been evicted")
    T.assert.eq(c2, 1, "available_docs should remain cached")
  end)
end)
