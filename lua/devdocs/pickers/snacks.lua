local render = require("devdocs.render")

local M = {}

function M.pick_entries(entries, opts, on_select)
  opts = opts or {}
  local snacks_picker = require("snacks.picker")
  local items = {}
  for idx, entry in ipairs(entries) do
    table.insert(items, {
      idx = idx,
      text = string.format("%s  %s", entry.display or entry.name, entry.annotation or ""),
      entry = entry,
    })
  end

  snacks_picker.pick({
    title = opts.prompt or "DevDocs",
    items = items,
    format = function(item)
      return {
        { item.entry.display or item.entry.name, "Normal" },
        { "  " },
        { item.entry.annotation or "", "Comment" },
      }
    end,
    preview = function(ctx)
      if ctx.item and ctx.item.entry and ctx.buf and vim.api.nvim_buf_is_valid(ctx.buf) then
        local width = ctx.win and vim.api.nvim_win_is_valid(ctx.win) and (vim.api.nvim_win_get_width(ctx.win) - 2) or 80
        render.render_entry_to_buf(ctx.buf, ctx.item.entry, { width = math.max(40, width) })
      end
    end,
    confirm = function(picker, item)
      picker:close()
      if item and item.entry and on_select then
        on_select(item.entry)
      end
    end,
  })
end

return M
