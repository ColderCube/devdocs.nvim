local config = require("devdocs.config")

local M = {}

local entries = {}

local function stop_timer(timer)
  if timer and not timer:is_closing() then
    timer:stop()
    timer:close()
  end
end

local function schedule_evict(key, entry)
  stop_timer(entry.timer)
  local ttl_ms = math.max(1, math.floor((config.get().cache_timeout or 900) * 1000))
  local timer = vim.uv.new_timer()
  entry.timer = timer
  timer:start(ttl_ms, 0, function()
    stop_timer(timer)
    if entries[key] == entry then
      entries[key] = nil
    end
  end)
end

function M.get_or_compute(key, fn)
  local existing = entries[key]
  if existing then
    schedule_evict(key, existing)
    return existing.value
  end

  local val = fn()
  local entry = { value = val, timer = nil }
  entries[key] = entry
  schedule_evict(key, entry)
  return val
end

function M.invalidate(prefix)
  for key, entry in pairs(entries) do
    if not prefix or vim.startswith(key, prefix) then
      stop_timer(entry.timer)
      entries[key] = nil
    end
  end
end

return M
