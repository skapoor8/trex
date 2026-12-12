local NavigationService = require("trex.services.navigation_service")
local Component = require("trex.ui.component")

local M = {}

local function chord_label(prefix, key)
  if not key or key == false then
    return nil
  end
  return prefix .. " " .. key
end

function M.build_entries(config)
  local prefix = config.prefix or "ctrl+b"
  local keys = config.keys or {}
  local entries = {}

  local function add(key_value, title, action, icon, action_args)
    local chord = chord_label(prefix, key_value)
    if chord then
      table.insert(entries, {
        id = action,
        key = chord,
        title = title,
        action = action,
        args = action_args,
        icon = icon,
      })
    end
  end

  -- Panes
  add(keys.split_right, "Split Right", "pane.split.right", "terminal")
  add(keys.split_down, "Split Down", "pane.split.down", "terminal")
  add(keys.focus_left, "Focus Pane Left", "pane.focus.left", "terminal")
  add(keys.focus_down, "Focus Pane Down", "pane.focus.down", "terminal")
  add(keys.focus_up, "Focus Pane Up", "pane.focus.up", "terminal")
  add(keys.focus_right, "Focus Pane Right", "pane.focus.right", "terminal")
  add(keys.resize, "Resize Panes (h/j/k/l, =, Esc)", "trex_resize_mode", "code")
  add(keys.zoom, "Zoom Pane", "pane.zoom", "code")
  add(keys.close_pane, "Close Pane", "pane.close", "terminal")

  -- Tabs
  add(keys.switch_tab, "Switch Tab...", "trex_switch_tab", "globe")
  add(keys.new_tab, "New Tab...", "trex_new_tab", "plus")
  add(keys.close_tab, "Close Tab", "trex_close_tab", "terminal")
  add(keys.rename_tab, "Rename Tab", "client.tab.rename", "code")
  add(keys.next_tab, "Next Tab", "client.tab.next", "globe")
  add(keys.prev_tab, "Previous Tab", "client.tab.previous", "globe")

  -- Sessions
  add(keys.switch_group, "Switch Session...", "trex_switch_group", "folder")
  add(keys.prev_group, "Previous Session", "session.previous", "folder")
  add(keys.next_group, "Next Session", "session.next", "folder")
  add(keys.rename_group, "Rename Session", "session.rename", "folder")
  add(keys.collapse_session, "Collapse Session", "session.collapse", "folder")
  add(keys.expand_session, "Expand Session", "session.expand", "folder")
  add(keys.collapse_other_sessions, "Collapse Other Sessions", "session.collapse_others", "folder")

  -- Worktrees
  add(keys.new_worktree, "New Worktree...", "trex_new_worktree", "branch")

  return entries
end

function M.to_pick_items(entries)
  local items = {}
  for _, entry in ipairs(entries or {}) do
    table.insert(items, {
      id = entry.id,
      title = entry.title,
      detail = entry.key,
      icon = entry.icon,
    })
  end
  return items
end

M.ShortcutsMenu = Component.define({
  name = "ShortcutsMenu",

  prepare = function(props)
    return {
      entries = M.build_entries(props.config or {}),
      args = type(props.args) == "table" and props.args or {},
    }
  end,

  bypass = function(props)
    return props.args.select
  end,

  render = function(props)
    return {
      kind = "pick",
      title = "Shortcuts",
      placeholder = "Filter shortcuts",
      items = M.to_pick_items(props.entries),
    }
  end,

  on_select = function(selected, props)
    local selected_args = nil
    for _, entry in ipairs(props.entries) do
      if entry.id == selected then
        selected_args = entry.args
        break
      end
    end
    return NavigationService.invoke_action(selected, selected_args)
  end,
})

function M.open(config, args)
  return M.ShortcutsMenu.run({ config = config, args = args })
end

return M
