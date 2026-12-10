local M = {}

function M.trim(value)
  return (string.gsub(value or "", "^%s*(.-)%s*$", "%1"))
end

function M.nonempty(value)
  if type(value) ~= "string" then
    return nil
  end
  local cleaned = M.trim(value)
  if cleaned == "" then
    return nil
  end
  return cleaned
end

function M.expand_home(path, home_override)
  if not path then
    return nil
  end
  local home = home_override or os.getenv("HOME")
  if home and path == "~" then
    return home
  end
  if home and string.sub(path, 1, 2) == "~/" then
    return home .. string.sub(path, 2)
  end
  return path
end

function M.normalize(path, home_override)
  if not path then
    return nil
  end
  local cleaned = string.gsub(M.expand_home(M.trim(path), home_override), "/+$", "")
  if cleaned == "" then
    return "/"
  end
  return cleaned
end

function M.basename(path)
  local cleaned = string.gsub(path or "", "/+$", "")
  local name = string.match(cleaned, "([^/]+)$")
  return name or cleaned
end

function M.is_under_root(path, root)
  local norm_path = M.normalize(path)
  local norm_root = M.normalize(root)
  if not norm_path or not norm_root then
    return false
  end
  if norm_path == norm_root then
    return true
  end
  return string.sub(norm_path, 1, #norm_root + 1) == norm_root .. "/"
end

function M.resolve_relative(base_dir, raw)
  local cleaned = M.trim(raw)
  if cleaned == "" then
    return nil
  end
  if string.sub(cleaned, 1, 1) ~= "/" then
    cleaned = base_dir .. "/" .. cleaned
  end
  return M.normalize(cleaned)
end

return M
