local M = {}

local function default_http_get(url)
  local res = vim.system({ "curl", "-fsSL", url }, { text = false }):wait()
  if res.code ~= 0 then
    return false, res.stderr or ("curl exited with code " .. tostring(res.code))
  end
  return true, res.stdout or ""
end

M.defaults = {
  data_dir = vim.fs.joinpath(vim.fn.stdpath("data"), "devdocs"),
  site_url = "https://devdocs.io",
  cdn_url = "https://documents.devdocs.io",
  separator = " » ",
  fontify_code_blocks = true,
  http_get = default_http_get,
}

M.values = vim.deepcopy(M.defaults)

function M.setup(opts)
  M.values = vim.tbl_deep_extend("force", vim.deepcopy(M.defaults), opts or {})
  return M.values
end

function M.get()
  return M.values
end

return M
