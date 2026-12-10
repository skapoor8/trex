local M = {}

local TERMINAL_SHELL = "com.superlogical.terminal.shell"

function M.queue_client_action(action, args)
  if
    type(rex) == "table"
    and type(rex.client) == "table"
    and type(rex.client.queue) == "function"
  then
    if args ~= nil then
      rex.client.queue(action, args)
    else
      rex.client.queue(action)
    end
    return true
  end
  return false
end

function M.invoke_action(action_id, args)
  if type(action_id) ~= "string" or action_id == "" then
    return nil
  end

  if string.find(action_id, ".", 1, true) then
    M.queue_client_action(action_id, args)
    return { queued = action_id }
  end

  if type(rex) == "table" and type(rex.invoke) == "function" then
    local result, err = rex.invoke(action_id, args)
    if err ~= nil then
      error(err, 0)
    end
    return result
  end

  return { invoked = action_id }
end

function M.get_session_view()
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

function M.list_sessions()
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
    M.queue_client_action("session.select", {
      session_id = session_id,
      window_id = window_id,
    })
  end
  return { session_id = session_id, window_id = window_id }
end

function M.select_session(session_id)
  if session_id then
    M.queue_client_action("session.select", { session_id = session_id })
  end
  return { session_id = session_id }
end

function M.open_worktree_tab(ctx, label, target_path)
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
      local view = M.get_session_view()
      session_id = type(view) == "table" and view.session_id or nil
    end
    if session_id then
      M.select_window(session_id, window_id)
    end
  end

  return window_id
end

return M
