local NavigationService = require("trex.services.navigation_service")

local M = {}

function M.get_view()
  if
    type(rex) ~= "table"
    or type(rex.session) ~= "table"
    or type(rex.session.view) ~= "function"
  then
    return nil
  end
  local view, err = rex.session.view({})
  if err ~= nil then
    error(err, 0)
  end
  return view
end

function M.list()
  if type(rex) ~= "table" or type(rex.call) ~= "function" then
    return nil
  end
  local list, err = rex.call("session.list")
  if err ~= nil then
    error(err, 0)
  end
  return type(list) == "table" and list.sessions or nil
end

function M.select_window(session_id, window_id)
  if session_id and window_id then
    NavigationService.queue_client_action("session.select", {
      session_id = session_id,
      window_id = window_id,
    })
  end
  return { session_id = session_id, window_id = window_id }
end

function M.select_session(session_id)
  if session_id then
    NavigationService.queue_client_action("session.select", { session_id = session_id })
  end
  return { session_id = session_id }
end

return M
