local Path = require("trex.utils.path")

local M = {}

function M.default_worktree_root(home_override)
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
  local base_root = string.gsub(Path.nonempty(root) or M.default_worktree_root(), "/+$", "")
  return base_root .. "/" .. repo_name .. "/" .. sanitized
end

function M.exec(argv, opts)
  if type(rex) ~= "table" or rex.exec == nil then
    return nil, "rex.exec is unavailable"
  end
  return rex.exec(argv, opts or { timeout = 30 })
end

function M.run(cwd, git_args)
  local argv = { "git", "-C", cwd }
  for _, arg in ipairs(git_args) do
    table.insert(argv, arg)
  end
  return M.exec(argv, { timeout = 30 })
end

function M.detect_repo(cwd)
  local res, err = M.run(cwd, { "rev-parse", "--show-toplevel" })
  if not res or not res.ok then
    return nil, (res and Path.trim(res.stderr)) or err or "not a git repository"
  end

  local toplevel = Path.normalize(res.stdout)
  local common_res = M.run(toplevel, { "rev-parse", "--git-common-dir" })
  local main_root = toplevel

  if common_res and common_res.ok then
    local common_dir = Path.resolve_relative(toplevel, common_res.stdout)
    if common_dir then
      local stripped = string.gsub(common_dir, "/%.git$", "")
      if stripped ~= common_dir and stripped ~= "" then
        main_root = stripped
      end
    end
  end

  return {
    root = main_root,
    toplevel = toplevel,
    name = Path.basename(main_root),
  }
end

function M.branch_exists(repo_dir, branch)
  local res = M.run(repo_dir, { "show-ref", "--verify", "--quiet", "refs/heads/" .. branch })
  return res ~= nil and res.ok == true
end

function M.list_branches(repo_dir)
  local res = M.run(repo_dir, { "for-each-ref", "--format=%(refname:short)", "refs/heads" })
  if not res or not res.ok then
    return {}
  end

  local branches = {}
  for line in string.gmatch(res.stdout or "", "[^\r\n]+") do
    local name = Path.trim(line)
    if name ~= "" then
      table.insert(branches, name)
    end
  end
  return branches
end

function M.current_branch(repo_dir)
  local res = M.run(repo_dir, { "rev-parse", "--abbrev-ref", "HEAD" })
  return (res and res.ok) and Path.trim(res.stdout) or "HEAD"
end

function M.dirty_count(repo_dir)
  local res = M.run(repo_dir, { "status", "--porcelain" })
  local count = 0
  if res and res.ok then
    for line in string.gmatch(res.stdout or "", "[^\r\n]+") do
      if Path.trim(line) ~= "" then
        count = count + 1
      end
    end
  end
  return count
end

function M.git_dirs(toplevel)
  local git_dir_res = M.run(toplevel, { "rev-parse", "--git-dir" })
  local common_res = M.run(toplevel, { "rev-parse", "--git-common-dir" })
  if not git_dir_res or not git_dir_res.ok or not common_res or not common_res.ok then
    return nil, nil
  end
  return Path.resolve_relative(toplevel, git_dir_res.stdout),
    Path.resolve_relative(toplevel, common_res.stdout)
end

function M.worktree_add(repo_root, target_path, branch, base)
  local exists = M.branch_exists(repo_root, branch)
  local add_args
  if exists then
    add_args = { "worktree", "add", target_path, branch }
  elseif Path.nonempty(base) then
    add_args = { "worktree", "add", "-b", branch, target_path, Path.trim(base) }
  else
    add_args = { "worktree", "add", "-b", branch, target_path }
  end

  local res, err = M.run(repo_root, add_args)
  if not res or not res.ok then
    error("git worktree add failed: " .. tostring((res and Path.trim(res.stderr)) or err), 0)
  end
end

function M.worktree_remove(main_root, target_path, force)
  local args = { "worktree", "remove" }
  if force then
    table.insert(args, "--force")
  end
  table.insert(args, target_path)

  local res, err = M.run(main_root, args)
  if not res or not res.ok then
    error("git worktree remove failed: " .. tostring((res and Path.trim(res.stderr)) or err), 0)
  end
end

function M.branch_delete(main_root, branch, force)
  local flag = force and "-D" or "-d"
  local res, err = M.run(main_root, { "branch", flag, branch })
  if not res or not res.ok then
    error("git branch delete failed: " .. tostring((res and Path.trim(res.stderr)) or err), 0)
  end
end

return M
