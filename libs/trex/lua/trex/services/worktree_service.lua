local Path = require("trex.utils.path")
local Git = require("trex.utils.git")
local SessionService = require("trex.services.session_service")

local M = {}

local TERMINAL_CREATOR = "com.superlogical.terminal"
local TERMINAL_SHELL = "com.superlogical.terminal.shell"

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

function M.add(repo, branch, base, worktree_root)
  local root = Path.expand_home(Path.nonempty(worktree_root) or Git.default_worktree_root())
  local target_path = Git.worktree_path(root, repo.name, branch)
  local parent_dir = string.gsub(root, "/+$", "") .. "/" .. repo.name

  local mk_res, mk_err = Git.exec({ "mkdir", "-p", parent_dir })
  if not mk_res or not mk_res.ok then
    error(
      "Failed to create worktree directory: "
        .. tostring((mk_res and Path.trim(mk_res.stderr)) or mk_err),
      0
    )
  end

  Git.worktree_add(repo.root, target_path, branch, base)
  return target_path
end

function M.open_tab(ctx, label, target_path)
  if
    type(rex) ~= "table"
    or type(rex.session) ~= "table"
    or type(rex.session.new_window) ~= "function"
    or type(rex.layout) ~= "table"
    or type(rex.layout.block) ~= "function"
  then
    return nil
  end

  local win, win_err = rex.session.new_window({
    window_label = label,
    layout = rex.layout.block({
      flavor = TERMINAL_SHELL,
      label = label,
      options = { cwd = target_path },
    }),
  })
  if win_err ~= nil then
    error(win_err, 0)
  end

  local window_id = type(win) == "table" and win.window_id or nil
  if window_id then
    local session_id = type(ctx) == "table" and ctx.session_id or nil
    if not session_id then
      local view = SessionService.get_view()
      session_id = type(view) == "table" and view.session_id or nil
    end
    if session_id then
      SessionService.select_window(session_id, window_id)
    end
  end

  return window_id
end

function M.inspect(cwd, worktree_root)
  local resolved_cwd = Path.nonempty(cwd)
  if not resolved_cwd then
    return nil
  end
  resolved_cwd = Path.expand_home(resolved_cwd)

  local repo = Git.detect_repo(resolved_cwd)
  if not repo then
    return nil
  end

  local git_dir, common_dir = Git.git_dirs(repo.toplevel)
  if not git_dir or not common_dir then
    return nil
  end

  local is_linked = git_dir ~= common_dir
  local dirty = Git.dirty_count(repo.toplevel)
  local root_base = Path.nonempty(worktree_root) or Git.default_worktree_root()

  return {
    root = repo.toplevel,
    main_root = repo.root,
    repo_name = repo.name,
    branch = Git.current_branch(repo.toplevel),
    is_linked_worktree = is_linked,
    is_managed = is_linked and Path.is_under_root(repo.toplevel, root_base),
    is_dirty = dirty > 0,
    dirty_count = dirty,
  }
end

function M.remove(info, opts)
  opts = type(opts) == "table" and opts or {}
  if type(info) ~= "table" or not info.is_managed then
    error("Refusing to remove unmanaged directory or main checkout", 0)
  end

  local force = opts.force == true
  Git.worktree_remove(info.main_root, info.root, force)

  local deleted_branch = nil
  if opts.delete_branch == true and info.branch and info.branch ~= "HEAD" then
    Git.branch_delete(info.main_root, info.branch, force)
    deleted_branch = info.branch
  end

  return {
    removed_path = info.root,
    deleted_branch = deleted_branch,
  }
end

return M
