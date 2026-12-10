local M = {}

local passed = 0
local failed = 0
local suite_stack = {}

function M.describe(name, fn)
  local ctx = {
    name = name,
    before_each = {},
  }
  table.insert(suite_stack, ctx)
  fn()
  table.remove(suite_stack)
end

function M.before_each(fn)
  local current = suite_stack[#suite_stack]
  assert(current ~= nil, "before_each must be called inside describe")
  table.insert(current.before_each, fn)
end

function M.it(name, fn)
  local labels = {}
  for _, ctx in ipairs(suite_stack) do
    table.insert(labels, ctx.name)
    for _, hook in ipairs(ctx.before_each) do
      hook()
    end
  end
  table.insert(labels, name)

  local ok, err = pcall(fn)
  if ok then
    passed = passed + 1
  else
    failed = failed + 1
    io.stderr:write("FAIL: " .. table.concat(labels, " > ") .. "\n  " .. tostring(err) .. "\n")
  end
end

function M.finish()
  if failed > 0 then
    error(tostring(failed) .. " spec(s) failed (" .. tostring(passed) .. " passed)", 0)
  end
  print("specs ok (" .. tostring(passed) .. " passed)")
end

return M
