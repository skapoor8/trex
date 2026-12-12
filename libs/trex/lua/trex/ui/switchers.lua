local List = require("trex.utils.list")
local SessionService = require("trex.services.session_service")
local Component = require("trex.ui.component")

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

M.TabSwitcher = Component.define({
  name = "TabSwitcher",

  prepare = function(props)
    local view = SessionService.get_view()
    if type(view) ~= "table" or type(view.windows) ~= "table" or #view.windows == 0 then
      return nil
    end
    return {
      view = view,
      args = type(props.args) == "table" and props.args or {},
    }
  end,

  bypass = function(props)
    return props.args.window_id
  end,

  render = function(props)
    return {
      kind = "pick",
      title = "Switch Tab",
      placeholder = "Filter tabs",
      items = M.build_tab_items(props.view.windows, props.view.active_window_id),
    }
  end,

  on_select = function(window_id, props)
    return SessionService.select_window(props.view.session_id, window_id)
  end,
})

M.SessionSwitcher = Component.define({
  name = "SessionSwitcher",

  prepare = function(props)
    local sessions = SessionService.list()
    if type(sessions) ~= "table" or #sessions == 0 then
      return nil
    end

    local args = type(props.args) == "table" and props.args or {}
    local target_id = args.session_id
    if not target_id and type(args.index) == "number" then
      local target = sessions[args.index]
      if not target then
        return nil
      end
      target_id = target.session_id
    end

    return {
      sessions = sessions,
      active_session_id = type(props.ctx) == "table" and props.ctx.session_id or nil,
      target_id = target_id,
    }
  end,

  bypass = function(props)
    return props.target_id
  end,

  render = function(props)
    return {
      kind = "pick",
      title = "Switch Session",
      placeholder = "Filter sessions",
      items = M.build_session_items(props.sessions, props.active_session_id),
    }
  end,

  on_select = function(session_id)
    return SessionService.select_session(session_id)
  end,
})

function M.switch_tab(ctx, args)
  return M.TabSwitcher.run({ ctx = ctx, args = args })
end

function M.switch_session(ctx, args)
  return M.SessionSwitcher.run({ ctx = ctx, args = args })
end

return M
