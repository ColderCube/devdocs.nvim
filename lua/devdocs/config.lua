local M = {}

local function default_http_get(url)
  local res = vim.system({ "curl", "-fsSL", url }, { text = false }):wait()
  if res.code ~= 0 then
    return false, res.stderr or ("curl exited with code " .. tostring(res.code))
  end
  return true, res.stdout or ""
end

local function default_http_get_async(url, cb)
  vim.system({ "curl", "-fsSL", url }, { text = false }, function(res)
    vim.schedule(function()
      if res.code ~= 0 then
        cb(false, res.stderr or ("curl exited with code " .. tostring(res.code)))
      else
        cb(true, res.stdout or "")
      end
    end)
  end)
end

M.defaults = {
  data_dir = vim.fs.joinpath(vim.fn.stdpath("data"), "devdocs"),
  site_url = "https://devdocs.io",
  cdn_url = "https://documents.devdocs.io",
  cache_timeout = 900,
  separator = " » ",
  fontify_code_blocks = true,
  window_select = false,
  picker = "auto",
  rendering_functions = {},
  http_get = default_http_get,
  http_get_async = nil, -- nil = use default_http_get_async (or wrap custom http_get)
  filetype_map = {
    sh = { "bash" },
    zsh = { "bash" },
    typescriptreact = { "typescript", "react" },
    javascriptreact = { "javascript", "react" },
    cpp = { "cpp" },
  },
  keymaps = {
    follow_link = { "<CR>", "<C-]>", "L" },
    open_external = "gx",
    go_back = { "<C-t>", "<BS>", "H" },
    go_forward = "<S-BS>",
    next_link = "<Tab>",
    prev_link = "<S-Tab>",
    next_section = "]]",
    prev_section = "[[",
    next_entry = "]e",
    prev_entry = "[e",
    next_page = "]p",
    prev_page = "[p",
    first_page = "[P",
    last_page = "]P",
    outline = "gO",
    goto_target = "g.",
    copy_url = "gy",
    lookup = "gs",
    goto_page = "gp",
    peruse = "gd",
    close = "q",
  },
}

M.values = vim.deepcopy(M.defaults)

function M.setup(opts)
  opts = opts or {}
  local merged = vim.tbl_deep_extend("force", vim.deepcopy(M.defaults), opts)
  if opts.keymaps == false then
    merged.keymaps = false
  end
  M.values = merged
  return M.values
end

function M.get()
  return M.values
end

local function match_target_slugs(targets, installed)
  local matched = {}
  local seen = {}
  for _, t in ipairs(targets) do
    for _, doc in ipairs(installed) do
      local slug = doc.slug
      if not seen[slug] and (slug == t or vim.startswith(slug, t .. "~")) then
        seen[slug] = true
        table.insert(matched, doc)
      end
    end
  end
  return matched
end

function M.resolve_docs(buf, installed)
  installed = installed or {}
  if #installed == 0 then
    return {}
  end

  buf = buf or vim.api.nvim_get_current_buf()
  local cur = vim.b[buf].devdocs_current_docs
  if cur then
    local list = type(cur) == "table" and cur or { cur }
    local matched = match_target_slugs(list, installed)
    if #matched > 0 then
      return matched
    end
  end

  local ft = vim.bo[buf].filetype
  if ft and ft ~= "" and ft ~= "devdocs" then
    local mapped = (M.values.filetype_map or {})[ft]
    if mapped then
      local list = type(mapped) == "table" and mapped or { mapped }
      local matched = match_target_slugs(list, installed)
      if #matched > 0 then
        return matched
      end
    end

    local auto = match_target_slugs({ ft }, installed)
    if #auto > 0 then
      return auto
    end
  end

  return installed
end

return M
