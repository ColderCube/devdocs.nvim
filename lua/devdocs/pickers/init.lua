local config = require("devdocs.config")

local M = {}

local function has_module(mod)
  if package.loaded[mod] ~= nil then
    return true
  end
  local ok = pcall(require, mod)
  return ok
end

function M.resolve()
  local pref = config.get().picker or "auto"
  if pref == "select" then
    return "select"
  end
  if pref == "snacks" then
    return has_module("snacks.picker") and "snacks" or "select"
  end
  if pref == "fzf-lua" then
    return has_module("fzf-lua") and "fzf-lua" or "select"
  end
  if pref == "telescope" then
    return has_module("telescope.pickers") and "telescope" or "select"
  end

  -- auto
  if has_module("snacks.picker") then
    return "snacks"
  elseif has_module("fzf-lua") then
    return "fzf-lua"
  elseif has_module("telescope.pickers") then
    return "telescope"
  end
  return "select"
end

function M.pick_entries(entries, opts, on_select)
  local backend = M.resolve()
  if backend == "snacks" then
    return require("devdocs.pickers.snacks").pick_entries(entries, opts, on_select)
  elseif backend == "fzf-lua" then
    return require("devdocs.pickers.fzf_lua").pick_entries(entries, opts, on_select)
  elseif backend == "telescope" then
    return require("devdocs.pickers.telescope").pick_entries(entries, opts, on_select)
  end
  return require("devdocs.pickers.select").pick_entries(entries, opts, on_select)
end

return M
