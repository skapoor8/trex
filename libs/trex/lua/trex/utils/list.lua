local M = {}

function M.rotate_to(items, start_idx)
  if not start_idx or start_idx <= 1 or start_idx > #items then
    return items
  end
  local rotated = {}
  for i = start_idx, #items do
    table.insert(rotated, items[i])
  end
  for i = 1, start_idx - 1 do
    table.insert(rotated, items[i])
  end
  return rotated
end

return M
