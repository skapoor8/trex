local function find_lua_files(dirs)
  local files = {}
  for _, dir in ipairs(dirs) do
    local p = io.popen('find "' .. dir .. '" -type f -name "*.lua" | sort')
    if p then
      for path in p:lines() do
        table.insert(files, path)
      end
      p:close()
    end
  end
  return files
end

local files = find_lua_files({ "lua", "tests" })
assert(#files > 0, "expected at least one Lua file to check")

for _, path in ipairs(files) do
  local chunk, err = loadfile(path)
  if not chunk then
    error("Syntax error in " .. path .. ": " .. tostring(err))
  end
end

print("syntax ok (" .. tostring(#files) .. " files)")
