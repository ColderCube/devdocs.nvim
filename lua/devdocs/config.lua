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
  http_get = default_http_get,
  http_get_async = nil, -- nil = use default_http_get_async (or wrap custom http_get)
  keymaps = {
    follow_link = { "<CR>", "<C-]>" },
    open_external = "gx",
    go_back = { "<C-t>", "<BS>" },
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

return M
