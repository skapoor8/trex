local PickerModel = require("trex.models.picker")
local NavigationService = require("trex.services.navigation_service")

local M = {}

function M.switch_tab(_, args)
  local view = NavigationService.get_session_view()
  if type(view) ~= "table" or type(view.windows) ~= "table" or #view.windows == 0 then
    return nil
  end

  local chosen = type(args) == "table" and args.window_id or nil
  if not chosen then
    if type(rex) ~= "table" or type(rex.ui) ~= "table" or type(rex.ui.pick) ~= "function" then
      return nil
    end
    chosen = rex.ui.pick({
      title = "Switch Tab",
      placeholder = "Filter tabs",
      items = PickerModel.build_tab_items(view.windows, view.active_window_id),
    })
  end

  if not chosen then
    return nil
  end

  return NavigationService.select_window(view.session_id, chosen)
end

function M.switch_session(ctx, args)
  local sessions = NavigationService.list_sessions()
  if type(sessions) ~= "table" or #sessions == 0 then
    return nil
  end

  args = type(args) == "table" and args or {}
  local chosen = args.session_id
  if not chosen and type(args.index) == "number" then
    local target = sessions[args.index]
    if not target then
      return nil
    end
    chosen = target.session_id
  end

  if not chosen then
    if type(rex) ~= "table" or type(rex.ui) ~= "table" or type(rex.ui.pick) ~= "function" then
      return nil
    end
    local active_session_id = type(ctx) == "table" and ctx.session_id or nil
    chosen = rex.ui.pick({
      title = "Switch Session",
      placeholder = "Filter sessions",
      items = PickerModel.build_session_items(sessions, active_session_id),
    })
  end

  if not chosen then
    return nil
  end

  return NavigationService.select_session(chosen)
end

return M
