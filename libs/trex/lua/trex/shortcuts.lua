local M = {}

local function seq(prefix, key)
  if not key or key == false then
    return nil
  end
  return prefix .. ">" .. key
end

function M.build_entries(config)
  local prefix = config.prefix or "ctrl+b"
  local keys = config.keys or {}
  local entries = {}

  local function add(key_value, title, action, icon)
    local chord = seq(prefix, key_value)
    if chord then
      table.insert(entries, {
        id = action,
        key = chord,
        title = title,
        action = action,
        icon = icon,
      })
    end
  end

  add(keys.split_right, "Split Pane Right", "pane.split.right", "terminal")
  add(keys.split_down, "Split Pane Down", "pane.split.down", "terminal")
  add(keys.new_tab, "New Tab or Worktree...", "trex_new_tab", "plus")
  add(keys.new_worktree, "New Git Worktree...", "trex_new_worktree", "branch")
  add(keys.zoom, "Toggle Pane Zoom", "pane.zoom", "code")
  add(keys.close_pane, "Close Focused Pane", "pane.close", "terminal")
  add(keys.next_tab, "Next Tab", "client.tab.next", "globe")
  add(keys.prev_tab, "Previous Tab", "client.tab.previous", "globe")

  table.insert(entries, {
    id = "trex_ping",
    key = "command palette",
    title = "trex: Ping",
    action = "trex_ping",
    icon = "star",
  })

  return entries
end

function M.to_pick_items(entries)
  local items = {}
  for _, entry in ipairs(entries) do
    table.insert(items, {
      id = entry.id,
      title = entry.title,
      subtitle = entry.key,
      detail = entry.action,
      icon = entry.icon,
    })
  end
  return items
end

function M.dispatch(action_id, args)
  if type(action_id) ~= "string" or action_id == "" then
    return nil
  end

  if string.find(action_id, ".", 1, true) then
    if
      type(rex) == "table"
      and type(rex.client) == "table"
      and type(rex.client.queue) == "function"
    then
      rex.client.queue(action_id, args)
    end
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

function M.open(config, args)
  local entries = M.build_entries(config)
  local selected = type(args) == "table" and args.select or nil

  if not selected then
    if type(rex) ~= "table" or type(rex.ui) ~= "table" or type(rex.ui.pick) ~= "function" then
      return nil
    end
    selected = rex.ui.pick({
      title = "trex Shortcuts",
      placeholder = "Filter shortcuts",
      items = M.to_pick_items(entries),
    })
  end

  if not selected then
    return nil
  end

  return M.dispatch(selected)
end

return M
