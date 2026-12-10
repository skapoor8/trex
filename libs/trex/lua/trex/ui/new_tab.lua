local WorktreeModel = require("trex.models.worktree")
local WorktreeService = require("trex.services.worktree_service")
local NavigationService = require("trex.services.navigation_service")

local M = {}

function M.new_worktree(ctx, args, config)
  args = type(args) == "table" and args or {}

  local repo_input = args.repo or WorktreeService.focused_cwd(ctx)
  if not WorktreeModel.nonempty(repo_input) then
    if type(rex) ~= "table" or type(rex.ui) ~= "table" or type(rex.ui.input) ~= "function" then
      error("Repository path is required", 0)
    end
    repo_input = rex.ui.input({
      title = "Git repository path",
      placeholder = "~/Projects/my-repo",
      confirm = "Use repository",
    })
    if not WorktreeModel.nonempty(repo_input) then
      return nil
    end
  end

  repo_input = WorktreeModel.expand_home(WorktreeModel.trim(repo_input))
  local repo, repo_err = WorktreeService.detect_repo(repo_input)
  if not repo then
    error("Not a git repository (" .. repo_input .. "): " .. tostring(repo_err), 0)
  end

  local interactive_branch = args.branch == nil
  local branch = args.branch
  if not WorktreeModel.nonempty(branch) then
    if type(rex) ~= "table" or type(rex.ui) ~= "table" or type(rex.ui.input) ~= "function" then
      error("Branch name is required", 0)
    end
    branch = rex.ui.input({
      title = "New worktree branch (" .. repo.name .. ")",
      placeholder = "feature/my-task",
      confirm = "Create worktree",
    })
    if not WorktreeModel.nonempty(branch) then
      return nil
    end
  end
  branch = WorktreeModel.trim(branch)

  local exists = WorktreeService.branch_exists(repo.root, branch)
  local base = args.base
  if not exists and not WorktreeModel.nonempty(base) and interactive_branch then
    local branches = WorktreeService.list_branches(repo.root)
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

  local worktree_root = WorktreeModel.nonempty(args.worktree_root)
    or WorktreeModel.nonempty(config and config.worktree_root)
  local target_path = WorktreeService.add(repo, branch, base, worktree_root)

  local window_id = nil
  if args.open_tab ~= false then
    window_id = NavigationService.open_worktree_tab(ctx, branch, target_path)
  end

  return {
    repo = repo.root,
    repo_name = repo.name,
    branch = branch,
    path = target_path,
    window_id = window_id,
  }
end

function M.new_tab(_, args)
  local choice = type(args) == "table" and args.choice or nil
  if not choice then
    if type(rex) ~= "table" or type(rex.ui) ~= "table" or type(rex.ui.pick) ~= "function" then
      return nil
    end
    choice = rex.ui.pick({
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
    })
  end

  if choice == "worktree" then
    return NavigationService.invoke_action("trex_new_worktree")
  elseif choice == "tab" then
    NavigationService.queue_client_action("client.tab.new")
    return { queued = "client.tab.new" }
  end

  return nil
end

return M
