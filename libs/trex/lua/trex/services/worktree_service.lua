local WorktreeModel = require("trex.models.worktree")

local M = {}

local TERMINAL_CREATOR = "com.superlogical.terminal"

local function exec_cmd(argv, opts)
  if type(rex) ~= "table" or rex.exec == nil then
    return nil, "rex.exec is unavailable"
  end
  return rex.exec(argv, opts or { timeout = 30 })
end

local function run_git(cwd, git_args)
  local argv = { "git", "-C", cwd }
  for _, arg in ipairs(git_args) do
    table.insert(argv, arg)
  end
  return exec_cmd(argv, { timeout = 30 })
end

function M.focused_cwd(ctx)
  if type(ctx) ~= "table" or not ctx.block_id then
    return nil
  end
  if type(rex) ~= "table" or type(rex.block) ~= "table" or type(rex.block.call) ~= "function" then
    return nil
  end

  local proc = rex.block.call(TERMINAL_CREATOR, "process", { block_id = ctx.block_id })
  if type(proc) == "table" and type(proc.foreground) == "table" and proc.foreground.cwd then
    return proc.foreground.cwd
  end

  local pwd_info = rex.block.call(TERMINAL_CREATOR, "pwd", { block_id = ctx.block_id })
  if type(pwd_info) == "table" and pwd_info.pwd then
    return pwd_info.pwd
  end

  return nil
end

function M.detect_repo(cwd)
  local res, err = run_git(cwd, { "rev-parse", "--show-toplevel" })
  if not res or not res.ok then
    return nil, (res and WorktreeModel.trim(res.stderr)) or err or "not a git repository"
  end

  local toplevel = WorktreeModel.normalize_path(res.stdout)
  local common_res = run_git(toplevel, { "rev-parse", "--git-common-dir" })
  local main_root = toplevel

  if common_res and common_res.ok then
    local common_dir = WorktreeModel.resolve_git_path(toplevel, common_res.stdout)
    if common_dir then
      local stripped = string.gsub(common_dir, "/%.git$", "")
      if stripped ~= common_dir and stripped ~= "" then
        main_root = stripped
      end
    end
  end

  return {
    root = main_root,
    name = WorktreeModel.basename(main_root),
  }
end

function M.branch_exists(repo_dir, branch)
  local res = run_git(repo_dir, { "show-ref", "--verify", "--quiet", "refs/heads/" .. branch })
  return res ~= nil and res.ok == true
end

function M.list_branches(repo_dir)
  local res = run_git(repo_dir, { "for-each-ref", "--format=%(refname:short)", "refs/heads" })
  if not res or not res.ok then
    return {}
  end

  local branches = {}
  for line in string.gmatch(res.stdout or "", "[^\r\n]+") do
    local name = WorktreeModel.trim(line)
    if name ~= "" then
      table.insert(branches, name)
    end
  end
  return branches
end

function M.add(repo, branch, base, worktree_root)
  local root =
    WorktreeModel.expand_home(WorktreeModel.nonempty(worktree_root) or WorktreeModel.default_root())
  local target_path = WorktreeModel.worktree_path(root, repo.name, branch)
  local parent_dir = string.gsub(root, "/+$", "") .. "/" .. repo.name

  local mk_res, mk_err = exec_cmd({ "mkdir", "-p", parent_dir })
  if not mk_res or not mk_res.ok then
    error(
      "Failed to create worktree directory: "
        .. tostring((mk_res and WorktreeModel.trim(mk_res.stderr)) or mk_err),
      0
    )
  end

  local exists = M.branch_exists(repo.root, branch)
  local add_args
  if exists then
    add_args = { "worktree", "add", target_path, branch }
  elseif WorktreeModel.nonempty(base) then
    add_args = { "worktree", "add", "-b", branch, target_path, WorktreeModel.trim(base) }
  else
    add_args = { "worktree", "add", "-b", branch, target_path }
  end

  local add_res, add_err = run_git(repo.root, add_args)
  if not add_res or not add_res.ok then
    error(
      "git worktree add failed: "
        .. tostring((add_res and WorktreeModel.trim(add_res.stderr)) or add_err),
      0
    )
  end

  return target_path
end

function M.inspect(cwd, worktree_root)
  local resolved_cwd = WorktreeModel.nonempty(cwd)
  if not resolved_cwd then
    return nil
  end
  resolved_cwd = WorktreeModel.expand_home(resolved_cwd)

  local top_res = run_git(resolved_cwd, { "rev-parse", "--show-toplevel" })
  if not top_res or not top_res.ok then
    return nil
  end
  local toplevel = WorktreeModel.normalize_path(top_res.stdout)

  local git_dir_res = run_git(toplevel, { "rev-parse", "--git-dir" })
  local common_res = run_git(toplevel, { "rev-parse", "--git-common-dir" })
  if not git_dir_res or not git_dir_res.ok or not common_res or not common_res.ok then
    return nil
  end

  local git_dir = WorktreeModel.resolve_git_path(toplevel, git_dir_res.stdout)
  local common_dir = WorktreeModel.resolve_git_path(toplevel, common_res.stdout)
  local is_linked = git_dir ~= nil and common_dir ~= nil and git_dir ~= common_dir

  local main_root = toplevel
  if common_dir then
    local stripped = string.gsub(common_dir, "/%.git$", "")
    if stripped ~= common_dir and stripped ~= "" then
      main_root = stripped
    end
  end

  local branch_res = run_git(toplevel, { "rev-parse", "--abbrev-ref", "HEAD" })
  local branch = (branch_res and branch_res.ok) and WorktreeModel.trim(branch_res.stdout) or "HEAD"

  local status_res = run_git(toplevel, { "status", "--porcelain" })
  local dirty_count = 0
  if status_res and status_res.ok then
    for line in string.gmatch(status_res.stdout or "", "[^\r\n]+") do
      if WorktreeModel.trim(line) ~= "" then
        dirty_count = dirty_count + 1
      end
    end
  end

  local root_base = WorktreeModel.nonempty(worktree_root) or WorktreeModel.default_root()
  local is_managed = is_linked and WorktreeModel.is_under_root(toplevel, root_base)

  return {
    root = toplevel,
    main_root = main_root,
    repo_name = WorktreeModel.basename(main_root),
    branch = branch,
    is_linked_worktree = is_linked,
    is_managed = is_managed,
    is_dirty = dirty_count > 0,
    dirty_count = dirty_count,
  }
end

function M.remove(info, opts)
  opts = type(opts) == "table" and opts or {}
  if type(info) ~= "table" or not info.is_managed then
    error("Refusing to remove unmanaged directory or main checkout", 0)
  end

  local force = opts.force == true
  local remove_args = { "worktree", "remove" }
  if force then
    table.insert(remove_args, "--force")
  end
  table.insert(remove_args, info.root)

  local rm_res, rm_err = run_git(info.main_root, remove_args)
  if not rm_res or not rm_res.ok then
    error(
      "git worktree remove failed: "
        .. tostring((rm_res and WorktreeModel.trim(rm_res.stderr)) or rm_err),
      0
    )
  end

  local deleted_branch = nil
  if opts.delete_branch == true and info.branch and info.branch ~= "HEAD" then
    local flag = force and "-D" or "-d"
    local br_res, br_err = run_git(info.main_root, { "branch", flag, info.branch })
    if not br_res or not br_res.ok then
      error(
        "git branch delete failed: "
          .. tostring((br_res and WorktreeModel.trim(br_res.stderr)) or br_err),
        0
      )
    end
    deleted_branch = info.branch
  end

  return {
    removed_path = info.root,
    deleted_branch = deleted_branch,
  }
end

return M
