local WorktreeService = require("trex.services.worktree_service")
local NavigationService = require("trex.services.navigation_service")

local M = {}

function M.close_tab(ctx, args, config)
  args = type(args) == "table" and args or {}
  local cwd = args.cwd or WorktreeService.focused_cwd(ctx)
  local root_override = args.worktree_root or (config and config.worktree_root)
  local info = cwd and WorktreeService.inspect(cwd, root_override) or nil

  local function close_tab_ui()
    if args.close_ui ~= false then
      NavigationService.queue_client_action("client.tab.close")
    end
  end

  if not info or not info.is_managed then
    close_tab_ui()
    return { action = "tab", managed = false }
  end

  local mode = args.mode
  local force = args.force == true

  if not mode then
    if type(rex) ~= "table" or type(rex.ui) ~= "table" or type(rex.ui.pick) ~= "function" then
      return nil
    end
    local dirty_tag = info.is_dirty and ("dirty (" .. tostring(info.dirty_count) .. " files)")
      or "clean"
    mode = rex.ui.pick({
      title = "Close Worktree Tab (" .. info.branch .. ")",
      placeholder = "Choose close action",
      items = {
        {
          id = "tab",
          title = "Close tab only",
          subtitle = info.root,
          detail = dirty_tag,
          icon = "terminal",
        },
        {
          id = info.is_dirty and "worktree_force" or "worktree",
          title = info.is_dirty and "Force remove worktree & close tab"
            or "Remove worktree & close tab",
          subtitle = "Keep branch " .. info.branch,
          detail = dirty_tag,
          icon = "branch",
        },
        {
          id = info.is_dirty and "worktree_and_branch_force" or "worktree_and_branch",
          title = info.is_dirty and "Force remove worktree, branch & close tab"
            or "Remove worktree, branch & close tab",
          subtitle = "Delete branch " .. info.branch,
          detail = dirty_tag,
          icon = "branch",
        },
      },
    })
  end

  if not mode then
    return nil
  end

  if mode == "tab" then
    close_tab_ui()
    return { action = "tab", managed = true, path = info.root }
  end

  if mode == "worktree_force" then
    mode = "worktree"
    force = true
  elseif mode == "worktree_and_branch_force" then
    mode = "worktree_and_branch"
    force = true
  end

  local rm_result = WorktreeService.remove(info, {
    force = force,
    delete_branch = (mode == "worktree_and_branch"),
  })
  close_tab_ui()

  return {
    action = mode,
    managed = true,
    removed_path = rm_result.removed_path,
    deleted_branch = rm_result.deleted_branch,
  }
end

return M
