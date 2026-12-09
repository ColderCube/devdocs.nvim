local M = {}

function M.pick_entries(entries, opts, on_select)
  opts = opts or {}
  vim.ui.select(entries, {
    prompt = opts.prompt or "DevDocs lookup:",
    format_item = function(item)
      return string.format("%s  (%s)", item.display or item.name, item.annotation or "")
    end,
  }, function(choice)
    if choice and on_select then
      on_select(choice)
    end
  end)
end

return M
