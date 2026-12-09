if vim.g.loaded_devdocs then
  return
end
vim.g.loaded_devdocs = 1

vim.api.nvim_create_user_command("DevdocsInstall", function(opts)
  require("devdocs").install(opts.args ~= "" and opts.args or nil)
end, {
  nargs = "?",
  desc = "Install a DevDocs documentation set",
})

vim.api.nvim_create_user_command("DevdocsLookup", function()
  require("devdocs").lookup()
end, {
  desc = "Look up a DevDocs documentation entry",
})
