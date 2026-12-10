local M = {}

local TERMINAL_CREATOR = "com.superlogical.terminal"

local function trim(value)
  return (string.gsub(value or "", "^%s*(.-)%s*$", "%1"))
end

local function nonempty(value)
  if type(value) ~= "string" then
    return nil
  end
  local cleaned = trim(value)
  if cleaned == "" then
    return nil
  end
  return cleaned
end

local function expand_home(path)
  if not path then
    return nil
  end
  local home = os.getenv("HOME")
  if home and path == "~" then
    return home
  end
  if home and string.sub(path, 1, 2) == "~/" then
    return home .. string.sub(path, 2)
  end
  return path
end

function M.default_root()
  local home = os.getenv("HOME") or ""
  return home .. "/.trex/worktrees"
end

function M.basename(path)
  local cleaned = string.gsub(path or "", "/+$", "")
  local name = string.match(cleaned, "([^/]+)$")
  return name or cleaned
end

function M.sanitize_branch(branch)
  local cleaned = trim(branch)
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
  local base_root = string.gsub(nonempty(root) or M.default_root(), "/+$", "")
  return base_root .. "/" .. repo_name .. "/" .. sanitized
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

function M.detect_repo(cwd)
  local res, err = run_git(cwd, { "rev-parse", "--show-toplevel" })
  if not res or not res.ok then
    return nil, (res and trim(res.stderr)) or err or "not a git repository"
  end

  local toplevel = trim(res.stdout)
  local common_res = run_git(toplevel, { "rev-parse", "--git-common-dir" })
  local main_root = toplevel

  if common_res and common_res.ok then
    local common_dir = trim(common_res.stdout)
    if string.sub(common_dir, 1, 1) ~= "/" then
      common_dir = toplevel .. "/" .. common_dir
    end
    local stripped = string.gsub(common_dir, "/%.git/?$", "")
    if stripped ~= common_dir and stripped ~= "" then
      main_root = stripped
    end
  end

  return {
    root = main_root,
    name = M.basename(main_root),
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
    local name = trim(line)
    if name ~= "" then
      table.insert(branches, name)
    end
  end
  return branches
end

function M.create(ctx, args, config)
  args = type(args) == "table" and args or {}

  local repo_input = args.repo or M.focused_cwd(ctx)
  if not repo_input or trim(repo_input) == "" then
    if type(rex) ~= "table" or type(rex.ui) ~= "table" or type(rex.ui.input) ~= "function" then
      error("Repository path is required", 0)
    end
    repo_input = rex.ui.input({
      title = "Git repository path",
      placeholder = "~/Projects/my-repo",
      confirm = "Use repository",
    })
    if not repo_input or trim(repo_input) == "" then
      return nil
    end
  end

  repo_input = expand_home(trim(repo_input))
  local repo, repo_err = M.detect_repo(repo_input)
  if not repo then
    error("Not a git repository (" .. repo_input .. "): " .. tostring(repo_err), 0)
  end

  local interactive_branch = args.branch == nil
  local branch = args.branch
  if not branch or trim(branch) == "" then
    if type(rex) ~= "table" or type(rex.ui) ~= "table" or type(rex.ui.input) ~= "function" then
      error("Branch name is required", 0)
    end
    branch = rex.ui.input({
      title = "New worktree branch (" .. repo.name .. ")",
      placeholder = "feature/my-task",
      confirm = "Create worktree",
    })
    if not branch or trim(branch) == "" then
      return nil
    end
  end
  branch = trim(branch)

  local exists = M.branch_exists(repo.root, branch)
  local base = args.base

  if not exists and (not base or trim(base) == "") and interactive_branch then
    local branches = M.list_branches(repo.root)
    if
      #branches > 0
      and type(rex) == "table"
      and type(rex.ui) == "table"
      and type(rex.ui.pick) == "function"
    then
      local items = {}
      for _, b in ipairs(branches) do
        table.insert(items, { id = b, title = b, icon = "branch" })
      end
      base = rex.ui.pick({
        title = "Base branch for " .. branch,
        placeholder = "Select base branch",
        items = items,
      })
      if not base then
        return nil
      end
    end
  end

  local root = expand_home(
    nonempty(args.worktree_root) or nonempty(config and config.worktree_root) or M.default_root()
  )
  local target_path = M.worktree_path(root, repo.name, branch)
  local parent_dir = string.gsub(root, "/+$", "") .. "/" .. repo.name

  local mk_res, mk_err = exec_cmd({ "mkdir", "-p", parent_dir })
  if not mk_res or not mk_res.ok then
    error(
      "Failed to create worktree directory: "
        .. tostring((mk_res and trim(mk_res.stderr)) or mk_err),
      0
    )
  end

  local add_args
  if exists then
    add_args = { "worktree", "add", target_path, branch }
  elseif base and trim(base) ~= "" then
    add_args = { "worktree", "add", "-b", branch, target_path, trim(base) }
  else
    add_args = { "worktree", "add", "-b", branch, target_path }
  end

  local add_res, add_err = run_git(repo.root, add_args)
  if not add_res or not add_res.ok then
    error("git worktree add failed: " .. tostring((add_res and trim(add_res.stderr)) or add_err), 0)
  end

  local window_id = nil
  if
    args.open_tab ~= false
    and type(rex) == "table"
    and type(rex.session) == "table"
    and type(rex.layout) == "table"
  then
    local win, win_err = rex.session.new_window({
      window_label = branch,
      layout = rex.layout.block({
        flavor = TERMINAL_CREATOR .. ".shell",
        label = branch,
        options = { cwd = target_path },
      }),
    })
    if win_err ~= nil then
      error(win_err, 0)
    end
    if type(win) == "table" then
      window_id = win.window_id
    end
  end

  return {
    repo = repo.root,
    repo_name = repo.name,
    branch = branch,
    path = target_path,
    window_id = window_id,
  }
end

return M
