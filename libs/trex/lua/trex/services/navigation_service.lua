local M = {}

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

return M
