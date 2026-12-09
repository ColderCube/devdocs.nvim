local render = require("devdocs.render")

local M = {}

function M.pick_entries(entries, opts, on_select)
  opts = opts or {}
  local pickers = require("telescope.pickers")
  local finders = require("telescope.finders")
  local conf = require("telescope.config").values
  local actions = require("telescope.actions")
  local action_state = require("telescope.actions.state")
  local previewers = require("telescope.previewers")

  local previewer = previewers.new_buffer_previewer({
    title = "DevDocs Preview",
    define_preview = function(self, entry)
      if entry and entry.value and self.state.bufnr then
        local width = self.state.winid and vim.api.nvim_win_is_valid(self.state.winid)
            and (vim.api.nvim_win_get_width(self.state.winid) - 2)
          or 80
        render.render_entry_to_buf(self.state.bufnr, entry.value, { width = math.max(40, width) })
      end
    end,
  })

  pickers.new(opts, {
    prompt_title = opts.prompt or "DevDocs",
    finder = finders.new_table({
      results = entries,
      entry_maker = function(item)
        local display = string.format("%s  (%s)", item.display or item.name, item.annotation or "")
        return {
          value = item,
          display = display,
          ordinal = (item.display or item.name) .. " " .. (item.annotation or ""),
        }
      end,
    }),
    sorter = conf.generic_sorter(opts),
    previewer = previewer,
    attach_mappings = function(prompt_bufnr)
      actions.select_default:replace(function()
        actions.close(prompt_bufnr)
        local selection = action_state.get_selected_entry()
        if selection and selection.value and on_select then
          on_select(selection.value)
        end
      end)
      return true
    end,
  }):find()
end

return M
