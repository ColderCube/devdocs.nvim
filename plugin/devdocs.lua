if vim.g.loaded_devdocs then
  return
end
vim.g.loaded_devdocs = 1

vim.api.nvim_set_hl(0, "DevdocsCodeBlock", { default = true, link = "NormalFloat" })

vim.api.nvim_create_user_command("DevdocsInstall", function(opts)
  require("devdocs").install(opts.args ~= "" and opts.args or nil)
end, {
  nargs = "?",
  desc = "Install a DevDocs documentation set",
})

vim.api.nvim_create_user_command("DevdocsDelete", function(opts)
  require("devdocs").delete(opts.args ~= "" and opts.args or nil)
end, {
  nargs = "?",
  desc = "Delete an installed DevDocs documentation set",
})

vim.api.nvim_create_user_command("DevdocsUpdateAll", function()
  require("devdocs").update_all()
end, {
  desc = "Update all outdated DevDocs documentation sets",
})

vim.api.nvim_create_user_command("DevdocsLookup", function(opts)
  require("devdocs").lookup({ ask_docs = opts.bang, query = opts.args ~= "" and opts.args or nil })
end, {
  bang = true,
  nargs = "?",
  desc = "Look up a DevDocs documentation entry (! to choose docset)",
})

vim.api.nvim_create_user_command("DevdocsPeruse", function(opts)
  require("devdocs").peruse(opts.args ~= "" and opts.args or nil)
end, {
  nargs = "?",
  desc = "Browse a DevDocs document starting from its first page",
})

vim.api.nvim_create_user_command("DevdocsOpen", function(opts)
  local parts = vim.split(opts.args, "%s+", { trimempty = true })
  if #parts < 2 then
    vim.notify("Usage: :DevdocsOpen <slug> <path>", vim.log.levels.ERROR)
    return
  end
  require("devdocs").open(parts[1], parts[2])
end, {
  nargs = "+",
  desc = "Open a specific DevDocs slug and page path",
})

vim.api.nvim_create_user_command("DevdocsSearch", function(opts)
  require("devdocs").search(opts.args ~= "" and opts.args or nil)
end, {
  nargs = "?",
  desc = "Search DevDocs on the web",
})

vim.api.nvim_create_user_command("DevdocsBookmark", function(opts)
  if opts.bang then
    local cur = require("devdocs.viewer").current_entry()
    if not cur then
      vim.notify("Not in a DevDocs buffer", vim.log.levels.WARN)
      return
    end
    local bm = require("devdocs.bookmarks").add(cur)
    vim.notify("Bookmarked " .. bm.slug .. "/" .. bm.path, vim.log.levels.INFO)
  else
    require("devdocs.bookmarks").pick()
  end
end, {
  bang = true,
  desc = "Open DevDocs bookmarks (! to bookmark current page)",
})
