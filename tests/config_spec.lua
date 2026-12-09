describe("devdocs.config filetype & buffer-local doc resolution (adversarial)", function()
  local config

  local installed = {
    { name = "Lua", slug = "lua~5.4", type = "lua", version = "5.4" },
    { name = "Python", slug = "python~3.12", type = "python", version = "3.12" },
    { name = "Bash", slug = "bash", type = "bash", version = "" },
    { name = "React", slug = "react", type = "react", version = "" },
    { name = "TypeScript", slug = "typescript", type = "typescript", version = "" },
  }

  before_each(function()
    for name in pairs(package.loaded) do
      if name == "devdocs.config" then
        package.loaded[name] = nil
      end
    end
    config = require("devdocs.config")
    config.setup()
  end)

  it("prioritizes vim.b.devdocs_current_docs and ignores nonexistent slugs gracefully", function()
    local buf = vim.api.nvim_create_buf(false, true)
    vim.bo[buf].filetype = "python"
    vim.b[buf].devdocs_current_docs = { "lua~5.4", "not-installed-slug" }

    local resolved = config.resolve_docs(buf, installed)
    T.assert.eq(#resolved, 1)
    T.assert.eq(resolved[1].slug, "lua~5.4")
    vim.api.nvim_buf_delete(buf, { force = true })
  end)

  it("maps filetypes via filetype_map (sh -> bash, typescriptreact -> typescript + react)", function()
    local buf = vim.api.nvim_create_buf(false, true)
    vim.bo[buf].filetype = "typescriptreact"

    local resolved = config.resolve_docs(buf, installed)
    local slugs = vim.tbl_map(function(d) return d.slug end, resolved)
    table.sort(slugs)
    T.assert.eq(slugs, { "react", "typescript" })

    vim.bo[buf].filetype = "sh"
    local sh_docs = config.resolve_docs(buf, installed)
    T.assert.eq(#sh_docs, 1)
    T.assert.eq(sh_docs[1].slug, "bash")
    vim.api.nvim_buf_delete(buf, { force = true })
  end)

  it("auto-matches versioned slugs by filetype prefix (python -> python~3.12) and falls back to all docs", function()
    local buf = vim.api.nvim_create_buf(false, true)
    vim.bo[buf].filetype = "python"
    local py = config.resolve_docs(buf, installed)
    T.assert.eq(#py, 1)
    T.assert.eq(py[1].slug, "python~3.12")

    -- Unknown filetype falls back to all installed docs
    vim.bo[buf].filetype = "zig"
    local fallback = config.resolve_docs(buf, installed)
    T.assert.eq(#fallback, #installed)
    vim.api.nvim_buf_delete(buf, { force = true })
  end)
end)
