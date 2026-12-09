-- Minimal Neovim init for headless test runs.
local root = vim.fn.getcwd()
vim.opt.runtimepath:prepend(root)
vim.opt.swapfile = false
vim.opt.backup = false
vim.opt.writebackup = false
vim.opt.shadafile = "NONE"
