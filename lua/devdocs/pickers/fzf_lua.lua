local M = {}

function M.pick_entries(entries, opts, on_select)
  opts = opts or {}
  local fzf = require("fzf-lua")
  local lines = {}
  local lookup = {}

  for i, entry in ipairs(entries) do
    local label = string.format("%d\t%s  (%s)", i, entry.display or entry.name, entry.annotation or "")
    table.insert(lines, label)
    lookup[label] = entry
  end

  fzf.fzf_exec(lines, {
    prompt = (opts.prompt or "DevDocs") .. "> ",
    fzf_opts = {
      ["--delimiter"] = "\t",
      ["--with-nth"] = "2..",
    },
    actions = {
      default = function(selected)
        if selected and selected[1] and lookup[selected[1]] and on_select then
          on_select(lookup[selected[1]])
        end
      end,
    },
  })
end

return M
