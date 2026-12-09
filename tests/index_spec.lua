describe("devdocs.index multi-doc merging & disambiguation (adversarial)", function()
  local tmp_dir

  local docs_json = vim.json.encode({
    { name = "Lua", slug = "lua~5.4", type = "lua", version = "5.4", mtime = 100 },
    { name = "Python", slug = "python~3.12", type = "python", version = "3.12", mtime = 100 },
  })

  before_each(function()
    tmp_dir = T.temp_dir()
    for name in pairs(package.loaded) do
      if name == "devdocs" or name:match("^devdocs%.") then
        package.loaded[name] = nil
      end
    end
    require("devdocs").setup({
      data_dir = tmp_dir,
      http_get = function(url)
        if url:match("/docs%.json$") then
          return true, docs_json
        elseif url:match("/lua~5%.4/db%.json") then
          return true, vim.json.encode({ ["sort"] = "<p>lua sort</p>", ["pcall"] = "<p>pcall</p>" })
        elseif url:match("/lua~5%.4/index%.json") then
          return true, vim.json.encode({
            entries = {
              { name = "sort", path = "sort", type = "Table" },
              { name = "pcall", path = "pcall", type = "" },
            },
            types = {},
          })
        elseif url:match("/python~3%.12/db%.json") then
          return true, vim.json.encode({ ["list.sort"] = "<p>py sort</p>" })
        elseif url:match("/python~3%.12/index%.json") then
          return true, vim.json.encode({
            entries = {
              { name = "sort", path = "list.sort", type = "Built-in" },
            },
            types = {},
          })
        end
        return false, "404"
      end,
    })
    require("devdocs.store").install("lua~5.4")
    require("devdocs.store").install("python~3.12")
  end)

  after_each(function()
    pcall(function() require("devdocs.cache").invalidate() end)
    T.rm_rf(tmp_dir)
  end)

  it("disambiguates duplicate entry names across multiple docs while leaving unique names untouched", function()
    local store = require("devdocs.store")
    local index = require("devdocs.index")

    local entries = index.entries(store.installed_docs())
    T.assert.eq(#entries, 3)

    local by_display = {}
    for _, e in ipairs(entries) do
      by_display[e.display] = e
    end

    T.assert.truthy(by_display["sort (1)"], "first duplicate should be disambiguated")
    T.assert.truthy(by_display["sort (2)"], "second duplicate should be disambiguated")
    T.assert.truthy(by_display["pcall"], "unique entry must NOT have count suffix")

    T.assert.eq(by_display["sort (1)"].annotation, "Lua 5.4 » Table")
    T.assert.eq(by_display["sort (2)"].annotation, "Python 3.12 » Built-in")
    -- Empty type omits trailing separator
    T.assert.eq(by_display["pcall"].annotation, "Lua 5.4")
  end)
end)
