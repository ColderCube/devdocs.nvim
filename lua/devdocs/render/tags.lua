local M = {}

local function child_by_tag(node, tag)
  for _, c in ipairs(node.children or {}) do
    if c.tag == tag then
      return c
    end
  end
  return nil
end

local function has_class(node, class_name)
  local cls = node.attrs and node.attrs.class
  if not cls or cls == "" then
    return false
  end
  for token in cls:gmatch("%S+") do
    if token == class_name then
      return true
    end
  end
  return false
end

M.builtins = {
  clojure = {
    span = function(node, ctx, walk)
      if node.attrs and node.attrs.id == "var-type" then
        ctx.emit_text(" [")
        for _, c in ipairs(node.children or {}) do
          walk(c)
        end
        ctx.emit_text("]")
      else
        for _, c in ipairs(node.children or {}) do
          walk(c)
        end
      end
    end,
  },
  sphinx = {
    span = function(node, ctx, walk)
      if has_class(node, "classifier") then
        ctx.emit_text(": ")
      end
      for _, c in ipairs(node.children or {}) do
        walk(c)
      end
    end,
  },
  ["*"] = {
    math = function(node, _ctx, walk)
      local sem = child_by_tag(node, "semantics")
      local ann = sem and child_by_tag(sem, "annotation")
      if ann then
        for _, c in ipairs(ann.children or {}) do
          walk(c)
        end
      else
        for _, c in ipairs(node.children or {}) do
          walk(c)
        end
      end
    end,
  },
}

local function lookup(tbl, key, tag)
  if type(tbl) ~= "table" or not key then
    return nil
  end
  local bucket = tbl[key]
  if type(bucket) == "table" then
    return bucket[tag]
  end
  return nil
end

function M.resolve(tag, doc, user_funcs)
  local slug = doc and doc.slug
  local dtype = doc and doc.type

  if user_funcs then
    local fn = lookup(user_funcs, slug, tag)
      or lookup(user_funcs, dtype, tag)
      or lookup(user_funcs, "*", tag)
    if fn then
      return fn
    end
  end

  return lookup(M.builtins, slug, tag)
    or lookup(M.builtins, dtype, tag)
    or lookup(M.builtins, "*", tag)
end

return M
