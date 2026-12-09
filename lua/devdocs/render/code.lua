local M = {}

local LANG_ALIASES = {
  sh = "bash",
  shell = "bash",
  zsh = "bash",
  js = "javascript",
  jsx = "javascript",
  ts = "typescript",
  tsx = "tsx",
  py = "python",
  rb = "ruby",
  rs = "rust",
  cs = "c_sharp",
  csharp = "c_sharp",
  yml = "yaml",
  md = "markdown",
  ["c++"] = "cpp",
  cxx = "cpp",
  elisp = "elisp",
  golang = "go",
}

function M.normalize_lang(raw)
  if not raw or raw == "" then
    return nil
  end
  local lang = raw:lower():match("^%s*([%w_%-%+]+)")
  if not lang then
    return nil
  end
  lang = LANG_ALIASES[lang] or lang
  local ok, resolved = pcall(vim.treesitter.language.get_lang, lang)
  if ok and resolved then
    return resolved
  end
  return lang
end

function M.highlight(code, raw_lang, start_row, prefix_bytes)
  local hls = {}
  if not code or code == "" then
    return hls
  end
  local lang = M.normalize_lang(raw_lang)
  if not lang then
    return hls
  end

  local ok_inspect = pcall(vim.treesitter.language.inspect, lang)
  if not ok_inspect then
    return hls
  end

  local ok_query, query = pcall(vim.treesitter.query.get, lang, "highlights")
  if not ok_query or not query then
    return hls
  end

  local ok_parser, parser = pcall(vim.treesitter.get_string_parser, code, lang)
  if not ok_parser or not parser then
    return hls
  end

  local ok_trees, trees = pcall(function()
    return parser:parse()
  end)
  if not ok_trees or not trees or not trees[1] then
    return hls
  end

  local lines = vim.split(code, "\n", { plain = true })
  local root = trees[1]:root()
  prefix_bytes = prefix_bytes or 0

  for id, node in query:iter_captures(root, code, 0, -1) do
    local name = query.captures[id]
    if name and not vim.startswith(name, "_") then
      local sr, sc, er, ec = node:range()
      local hl_group = "@" .. name
      for r = sr, er do
        local line = lines[r + 1]
        if line then
          local c1 = (r == sr) and sc or 0
          local c2 = (r == er) and ec or #line
          if c2 > #line then
            c2 = #line
          end
          if c2 > c1 then
            table.insert(hls, {
              row = start_row + r,
              col = prefix_bytes + c1,
              end_col = prefix_bytes + c2,
              hl_group = hl_group,
              priority = 110,
            })
          end
        end
      end
    end
  end

  return hls
end

return M
