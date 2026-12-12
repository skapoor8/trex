local Path = require("trex.utils.path")
local Git = require("trex.utils.git")
local WorktreeService = require("trex.services.worktree_service")
local NavigationService = require("trex.services.navigation_service")
local Component = require("trex.ui.component")

local M = {}

M.RepoPrompt = Component.define({
  name = "RepoPrompt",

  bypass = function(props)
    return Path.nonempty(props.args and props.args.repo) or Path.nonempty(props.focused_cwd)
  end,

  render = function()
    return {
      kind = "input",
      title = "Git repository path",
      placeholder = "~/Projects/my-repo",
      confirm = "Use repository",
    }
  end,

  on_unavailable = function()
    error("Repository path is required", 0)
  end,

  on_select = function(value)
    return Path.nonempty(value)
  end,
})

M.BranchPrompt = Component.define({
  name = "BranchPrompt",

  bypass = function(props)
    return Path.nonempty(props.args and props.args.branch)
  end,

  render = function(props)
    return {
      kind = "input",
      title = "New worktree branch (" .. props.repo.name .. ")",
      placeholder = "feature/my-task",
      confirm = "Create worktree",
    }
  end,

  on_unavailable = function()
    error("Branch name is required", 0)
  end,

  on_select = function(value)
    return Path.nonempty(value)
  end,
})

M.BaseBranchPrompt = Component.define({
  name = "BaseBranchPrompt",

  render = function(props)
    local items = {}
    for _, branch in ipairs(props.branches or {}) do
      table.insert(items, { id = branch, title = branch, icon = "branch" })
    end
    return {
      kind = "pick",
      title = "Base branch for " .. props.branch,
      placeholder = "Select base branch",
      items = items,
    }
  end,

  on_select = function(value)
    return { cancelled = false, value = value }
  end,

  on_unavailable = function()
    return { cancelled = false, value = nil }
  end,

  on_cancel = function()
    return { cancelled = true }
  end,
})

M.NewTabMenu = Component.define({
  name = "NewTabMenu",

  bypass = function(props)
    return type(props.args) == "table" and props.args.choice or nil
  end,

  render = function()
    return {
      kind = "pick",
      title = "New Tab",
      placeholder = "Choose tab type",
      items = {
        {
          id = "worktree",
          title = "New git worktree...",
          subtitle = "Create a git worktree and open a tab in this session",
          icon = "branch",
        },
        {
          id = "tab",
          title = "Plain terminal tab",
          subtitle = "Open a blank shell tab in this session",
          icon = "terminal",
        },
      },
    }
  end,

  on_select = function(choice)
    if choice == "worktree" then
      return NavigationService.invoke_action("trex_new_worktree")
    elseif choice == "tab" then
      NavigationService.queue_client_action("client.tab.new")
      return { queued = "client.tab.new" }
    end
    return nil
  end,
})

function M.new_worktree(ctx, args, config)
  args = type(args) == "table" and args or {}

  local repo_input = M.RepoPrompt.run({
    args = args,
    focused_cwd = WorktreeService.focused_cwd(ctx),
  })
  if not repo_input then
    return nil
  end

  repo_input = Path.expand_home(Path.trim(repo_input))
  local repo, repo_err = Git.detect_repo(repo_input)
  if not repo then
    error("Not a git repository (" .. repo_input .. "): " .. tostring(repo_err), 0)
  end

  local interactive_branch = args.branch == nil
  local branch = M.BranchPrompt.run({ args = args, repo = repo })
  if not branch then
    return nil
  end
  branch = Path.trim(branch)

  local exists = Git.branch_exists(repo.root, branch)
  local base = args.base
  if not exists and not Path.nonempty(base) and interactive_branch then
    local branches = Git.list_branches(repo.root)
    if #branches > 0 then
      local picked = M.BaseBranchPrompt.run({ branch = branch, branches = branches })
      if picked.cancelled then
        return nil
      end
      base = picked.value
    end
  end

  local worktree_root = Path.nonempty(args.worktree_root)
    or Path.nonempty(config and config.worktree_root)
  local target_path = WorktreeService.add(repo, branch, base, worktree_root)

  local window_id = nil
  if args.open_tab ~= false then
    window_id = WorktreeService.open_tab(ctx, branch, target_path)
  end

  return {
    repo = repo.root,
    repo_name = repo.name,
    branch = branch,
    path = target_path,
    window_id = window_id,
  }
end

function M.new_tab(ctx, args)
  return M.NewTabMenu.run({ ctx = ctx, args = args })
end

return M
