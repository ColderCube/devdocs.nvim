local html_parser = require("devdocs.render.html")
local layout = require("devdocs.render.layout")

local M = {}

M.namespace = vim.api.nvim_create_namespace("devdocs")

function M.render_html(html, opts)
  local dom = html_parser.parse(html)
  return layout.layout(dom, opts)
end

function M.apply_to_buf(buf, result)
  vim.bo[buf].modifiable = true
  vim.api.nvim_buf_clear_namespace(buf, M.namespace, 0, -1)
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, result.lines)

  local line_count = #result.lines
  for _, h in ipairs(result.highlights) do
    if h.row >= 0 and h.row < line_count and h.end_col > h.col then
      local line_len = #result.lines[h.row + 1]
      local col = math.min(h.col, line_len)
      local end_col = math.min(h.end_col, line_len)
      if end_col > col then
        vim.api.nvim_buf_set_extmark(buf, M.namespace, h.row, col, {
          end_col = end_col,
          hl_group = h.hl_group,
          priority = h.priority or 100,
        })
      end
    end
  end

  vim.bo[buf].modifiable = false
  return result
end

function M.render_html_to_buf(buf, html, opts)
  local result = M.render_html(html, opts)
  return M.apply_to_buf(buf, result)
end

function M.render_entry_to_buf(buf, entry, opts)
  opts = vim.tbl_extend("force", { doc = entry.doc }, opts or {})
  local store = require("devdocs.store")
  local html = store.read_page(entry.doc.slug, entry.path)
  return M.render_html_to_buf(buf, html, opts)
end

return M
