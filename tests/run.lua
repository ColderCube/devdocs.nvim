-- Lightweight headless BDD test runner for devdocs.nvim.
-- Usage: nvim --headless -u tests/minimal_init.lua -l tests/run.lua [spec_filter]

local root = vim.fn.getcwd()
vim.opt.runtimepath:prepend(root)

local M = {}

local suites = {}
local current_suite = nil

local function fmt(v)
  return vim.inspect(v)
end

local assert_mod = {}

function assert_mod.eq(actual, expected, msg)
  if not vim.deep_equal(actual, expected) then
    error(
      string.format(
        "%s\n  expected: %s\n  actual:   %s",
        msg or "assertion failed (eq)",
        fmt(expected),
        fmt(actual)
      ),
      2
    )
  end
end

function assert_mod.neq(actual, unexpected, msg)
  if vim.deep_equal(actual, unexpected) then
    error(
      string.format(
        "%s\n  did not expect: %s",
        msg or "assertion failed (neq)",
        fmt(unexpected)
      ),
      2
    )
  end
end

function assert_mod.truthy(val, msg)
  if not val then
    error(
      string.format("%s\n  got: %s", msg or "expected truthy value", fmt(val)),
      2
    )
  end
end

function assert_mod.falsy(val, msg)
  if val then
    error(
      string.format("%s\n  got: %s", msg or "expected falsy value", fmt(val)),
      2
    )
  end
end

function assert_mod.match(str, pattern, msg)
  if type(str) ~= "string" or not str:find(pattern) then
    error(
      string.format(
        "%s\n  pattern: %s\n  actual:  %s",
        msg or "pattern did not match",
        fmt(pattern),
        fmt(str)
      ),
      2
    )
  end
end

function assert_mod.contains(haystack, needle, msg)
  if type(haystack) == "string" then
    if not haystack:find(needle, 1, true) then
      error(
        string.format(
          "%s\n  expected substring: %s\n  in: %s",
          msg or "substring not found",
          fmt(needle),
          fmt(haystack)
        ),
        2
      )
    end
  elseif type(haystack) == "table" then
    for _, v in ipairs(haystack) do
      if vim.deep_equal(v, needle) then
        return
      end
    end
    error(
      string.format(
        "%s\n  expected item: %s\n  in list: %s",
        msg or "item not found in list",
        fmt(needle),
        fmt(haystack)
      ),
      2
    )
  else
    error("assert.contains expects string or table", 2)
  end
end

function assert_mod.throws(fn, pattern, msg)
  local ok, err = pcall(fn)
  if ok then
    error(msg or "expected function to throw, but it succeeded", 2)
  end
  if pattern and not tostring(err):find(pattern) then
    error(
      string.format(
        "%s\n  expected error matching: %s\n  got: %s",
        msg or "error did not match pattern",
        fmt(pattern),
        tostring(err)
      ),
      2
    )
  end
end

local function make_temp_dir()
  local dir = vim.fn.tempname()
  vim.fn.mkdir(dir, "p")
  return dir
end

local function rm_rf(dir)
  if dir and vim.fn.isdirectory(dir) == 1 then
    vim.fn.delete(dir, "rf")
  end
end

local function wait_until(pred, timeout_ms)
  local ok = vim.wait(timeout_ms or 3000, pred, 10)
  if not ok then
    error("timed out waiting for condition", 2)
  end
end

-- Expose test DSL globally for *_spec.lua files.
_G.T = {
  assert = assert_mod,
  temp_dir = make_temp_dir,
  rm_rf = rm_rf,
  wait_until = wait_until,
}

_G.describe = function(name, fn)
  local suite = {
    name = name,
    tests = {},
    before_each = nil,
    after_each = nil,
  }
  local prev = current_suite
  current_suite = suite
  table.insert(suites, suite)
  fn()
  current_suite = prev
end

_G.before_each = function(fn)
  assert(current_suite, "before_each must be inside describe")
  current_suite.before_each = fn
end

_G.after_each = function(fn)
  assert(current_suite, "after_each must be inside describe")
  current_suite.after_each = fn
end

_G.it = function(name, fn)
  assert(current_suite, "it must be inside describe")
  table.insert(current_suite.tests, { name = name, fn = fn })
end

-- Discover spec files.
local filter = arg and arg[1] or nil
local spec_files = vim.fn.globpath(root .. "/tests", "*_spec.lua", false, true)
table.sort(spec_files)

for _, file in ipairs(spec_files) do
  if not filter or file:find(filter, 1, true) then
    dofile(file)
  end
end

local passed = 0
local failed = 0
local failures = {}

for _, suite in ipairs(suites) do
  for _, test in ipairs(suite.tests) do
    local ok, err = xpcall(function()
      if suite.before_each then
        suite.before_each()
      end
      local test_ok, test_err = xpcall(test.fn, debug.traceback)
      if suite.after_each then
        pcall(suite.after_each)
      end
      if not test_ok then
        error(test_err, 0)
      end
    end, debug.traceback)

    if ok then
      passed = passed + 1
    else
      failed = failed + 1
      table.insert(failures, {
        suite = suite.name,
        test = test.name,
        err = err,
      })
    end
  end
end

for _, f in ipairs(failures) do
  io.stderr:write(string.format("\nFAIL: %s > %s\n%s\n", f.suite, f.test, f.err))
end

io.stdout:write(string.format("\nRan %d tests: %d passed, %d failed\n", passed + failed, passed, failed))

if failed > 0 then
  vim.cmd("cquit 1")
else
  vim.cmd("qall!")
end

return M
