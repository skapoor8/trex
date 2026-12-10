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

function M.normalize_path(path, home_override)
  if not path then
    return nil
  end
  local cleaned = string.gsub(M.expand_home(M.trim(path), home_override), "/+$", "")
  if cleaned == "" then
    return "/"
  end
  return cleaned
end

function M.default_root(home_override)
  local home = home_override or os.getenv("HOME") or ""
  return home .. "/.trex/worktrees"
end

function M.basename(path)
  local cleaned = string.gsub(path or "", "/+$", "")
  local name = string.match(cleaned, "([^/]+)$")
  return name or cleaned
end

function M.sanitize_branch(branch)
  local cleaned = M.trim(branch)
  cleaned = string.gsub(cleaned, "[^%w%.%-%_]+", "-")
  cleaned = string.gsub(cleaned, "%-+", "-")
  cleaned = string.gsub(cleaned, "^[%.%-]+", "")
  cleaned = string.gsub(cleaned, "[%.%-]+$", "")
  return cleaned
end

function M.worktree_path(root, repo_name, branch)
  local sanitized = M.sanitize_branch(branch)
  if sanitized == "" then
    error("Invalid branch name: " .. tostring(branch), 0)
  end
  local base_root = string.gsub(M.nonempty(root) or M.default_root(), "/+$", "")
  return base_root .. "/" .. repo_name .. "/" .. sanitized
end

function M.is_under_root(path, root)
  local norm_path = M.normalize_path(path)
  local norm_root = M.normalize_path(root)
  if not norm_path or not norm_root then
    return false
  end
  if norm_path == norm_root then
    return true
  end
  return string.sub(norm_path, 1, #norm_root + 1) == norm_root .. "/"
end

function M.resolve_git_path(toplevel, raw)
  local cleaned = M.trim(raw)
  if cleaned == "" then
    return nil
  end
  if string.sub(cleaned, 1, 1) ~= "/" then
    cleaned = toplevel .. "/" .. cleaned
  end
  return M.normalize_path(cleaned)
end

return M
