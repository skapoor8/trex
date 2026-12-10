local Path = require("trex.utils.path")

local M = {}

function M.default_root(home_override)
  local home = home_override or os.getenv("HOME") or ""
  return home .. "/.trex/worktrees"
end

function M.sanitize_branch(branch)
  local cleaned = Path.trim(branch)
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
  local base_root = string.gsub(Path.nonempty(root) or M.default_root(), "/+$", "")
  return base_root .. "/" .. repo_name .. "/" .. sanitized
end

return M
