local List = require("trex.utils.list")
local NavigationService = require("trex.services.navigation_service")

local M = {}

function M.build_tab_items(windows, active_window_id)
  local items = {}
  local active_idx = nil
  for i, win in ipairs(windows or {}) do
    local label = (win.label and win.label ~= "" and win.label) or ("Tab " .. tostring(i))
    local is_active = active_window_id ~= nil and win.window_id == active_window_id
    if is_active then
      active_idx = i
    end
    table.insert(items, {
      id = win.window_id,
      title = tostring(i) .. ": " .. label,
      detail = is_active and "active" or nil,
      icon = "terminal",
    })
  end
  return List.rotate_to(items, active_idx)
end

function M.build_session_items(sessions, active_session_id)
  local items = {}
  local active_idx = nil
  for i, sess in ipairs(sessions or {}) do
    local label = (sess.label and sess.label ~= "" and sess.label) or ("Session " .. tostring(i))
    local is_active = active_session_id ~= nil and sess.session_id == active_session_id
    if is_active then
      active_idx = i
    end
    table.insert(items, {
      id = sess.session_id,
      title = tostring(i) .. ": " .. label,
      detail = is_active and "active" or nil,
      icon = "folder",
    })
  end
  return List.rotate_to(items, active_idx)
end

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
      items = M.build_tab_items(view.windows, view.active_window_id),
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
      items = M.build_session_items(sessions, active_session_id),
    })
  end

  if not chosen then
    return nil
  end

  return NavigationService.select_session(chosen)
end

return M
