local Config = require("trex.config")
local Path = require("trex.utils.path")
local Git = require("trex.utils.git")
local List = require("trex.utils.list")
local WorktreeService = require("trex.services.worktree_service")
local SessionService = require("trex.services.session_service")
local NavigationService = require("trex.services.navigation_service")
local Component = require("trex.ui.component")
local Shortcuts = require("trex.ui.shortcuts")
local Switchers = require("trex.ui.switchers")
local NewTab = require("trex.ui.new_tab")
local CloseTab = require("trex.ui.close_tab")

local M = {}

M.defaults = Config.defaults
M.config = Config
M.utils = {
  path = Path,
  git = Git,
  list = List,
}
M.services = {
  worktree = WorktreeService,
  session = SessionService,
  navigation = NavigationService,
}
M.ui = {
  component = Component,
  shortcuts = Shortcuts,
  switchers = Switchers,
  new_tab = NewTab,
  close_tab = CloseTab,
}

local function bind_mode(mode_name, key, action, args)
  if not key or key == false then
    return
  end
  local full_key = mode_name .. "/" .. key
  if args ~= nil then
    rex.bind(full_key, action, args)
  else
    rex.bind(full_key, action)
  end
end

local function register_actions(config)
  rex.action({
    name = "trex_ping",
    title = "Ping",
    category = "trex",
    run = function()
      return "pong"
    end,
  })

  rex.action({
    name = "trex_shortcuts",
    title = "Shortcuts",
    description = "Show configured trex keyboard shortcuts and run one",
    category = "Worktrees",
    keywords = "trex shortcuts help keymap",
    args = { select = "string?" },
    run = function(_, args)
      return Shortcuts.open(config, args)
    end,
  })

  rex.action({
    name = "trex_resize_mode",
    title = "Resize Panes",
    description = "Enter pane resize mode",
    category = "Pane",
    keywords = "trex resize pane",
    run = function()
      NavigationService.queue_client_action("client.mode.enter", { name = "pane-resize" })
      return { mode = "pane-resize" }
    end,
  })

  rex.action({
    name = "trex_new_worktree",
    title = "Worktree...",
    description = "Create a git worktree and open a new tab in the active session",
    category = "Worktrees",
    keywords = "trex worktree git branch tab",
    args = {
      repo = "string?",
      branch = "string?",
      base = "string?",
      worktree_root = "string?",
      open_tab = "boolean?",
    },
    run = function(ctx, args)
      return NewTab.new_worktree(ctx, args, config)
    end,
  })

  rex.action({
    name = "trex_switch_tab",
    title = "Switch Tab...",
    description = "Fuzzy-switch to a tab in the active session",
    category = "Tab",
    keywords = "trex tab switch window jump",
    args = { window_id = "string?" },
    run = function(ctx, args)
      return Switchers.switch_tab(ctx, args)
    end,
  })

  rex.action({
    name = "trex_switch_group",
    title = "Switch Session...",
    description = "Fuzzy-switch or jump by index to a session",
    category = "Session",
    keywords = "trex session group switch jump",
    args = { session_id = "string?", index = "integer?" },
    run = function(ctx, args)
      return Switchers.switch_session(ctx, args)
    end,
  })

  rex.action({
    name = "trex_close_tab",
    title = "Close Tab",
    description = "Close the active tab, offering worktree cleanup for managed trex worktrees",
    category = "Tab",
    keywords = "trex close tab worktree remove",
    args = {
      cwd = "string?",
      worktree_root = "string?",
      mode = "string?",
      force = "boolean?",
      close_ui = "boolean?",
    },
    run = function(ctx, args)
      return CloseTab.close_tab(ctx, args, config)
    end,
  })

  rex.action({
    name = "trex_new_tab",
    title = "New Tab...",
    description = "Choose between creating a git worktree tab or a plain terminal tab",
    category = "Tab",
    keywords = "trex tab worktree new",
    args = { choice = "string?" },
    run = function(ctx, args)
      return NewTab.new_tab(ctx, args)
    end,
  })
end

local function register_bindings(config)
  if type(rex.bind) ~= "function" then
    return
  end

  local prefix = config.prefix
  local keys = config.keys

  if type(rex.bindings) == "function" and type(rex.unbind) == "function" then
    for _, binding in ipairs(rex.bindings({ key = prefix })) do
      if not binding.mode then
        rex.unbind(binding)
      end
    end
  end

  if type(rex.mode) == "function" then
    rex.mode("leader", { exclusive = true })
  end
  rex.bind(prefix, "client.mode.enter", { name = "leader", once = true })

  -- Panes
  bind_mode("leader", keys.split_right, "pane.split.right")
  bind_mode("leader", keys.split_down, "pane.split.down")
  bind_mode("leader", keys.focus_left, "pane.focus.left")
  bind_mode("leader", keys.focus_down, "pane.focus.down")
  bind_mode("leader", keys.focus_up, "pane.focus.up")
  bind_mode("leader", keys.focus_right, "pane.focus.right")
  if keys.resize and keys.resize ~= false then
    if type(rex.mode) == "function" then
      rex.mode("pane-resize", { exclusive = true })
    end
    bind_mode("leader", keys.resize, "trex_resize_mode")

    rex.bind("pane-resize/h", "pane.resize", { direction = "left" })
    rex.bind("pane-resize/j", "pane.resize", { direction = "down" })
    rex.bind("pane-resize/k", "pane.resize", { direction = "up" })
    rex.bind("pane-resize/l", "pane.resize", { direction = "right" })
    rex.bind("pane-resize/=", "pane.balance")
    rex.bind("pane-resize/q", "client.mode.exit_all")
  end
  bind_mode("leader", keys.zoom, "pane.zoom")
  bind_mode("leader", keys.close_pane, "pane.close")

  -- Tabs
  bind_mode("leader", keys.switch_tab, "trex_switch_tab")
  bind_mode("leader", keys.new_tab, "trex_new_tab")
  bind_mode("leader", keys.close_tab, "trex_close_tab")
  bind_mode("leader", keys.rename_tab, "client.tab.rename")
  bind_mode("leader", keys.next_tab, "client.tab.next")
  bind_mode("leader", keys.prev_tab, "client.tab.previous")

  -- Sessions
  bind_mode("leader", keys.switch_group, "trex_switch_group")
  bind_mode("leader", keys.prev_group, "session.previous")
  bind_mode("leader", keys.next_group, "session.next")
  bind_mode("leader", keys.rename_group, "session.rename")
  bind_mode("leader", keys.collapse_session, "session.collapse")
  bind_mode("leader", keys.expand_session, "session.expand")
  bind_mode("leader", keys.collapse_other_sessions, "session.collapse_others")

  -- Worktrees and help
  bind_mode("leader", keys.new_worktree, "trex_new_worktree")
  bind_mode("leader", keys.shortcuts, "trex_shortcuts")

  if keys.passthrough then
    bind_mode("leader", prefix, "pane.send_key", { key = prefix })
  end

  if config.override_new_tab then
    rex.bind("cmd+t", "trex_new_tab")
  end

  if config.tab_nav then
    rex.bind("shift+cmd+[", "client.tab.previous")
    rex.bind("shift+cmd+]", "client.tab.next")
    rex.bind("alt+cmd+up", "session.previous")
    rex.bind("alt+cmd+down", "session.next")
    for i = 1, 9 do
      rex.bind("cmd+" .. tostring(i), "client.tab.goto", { index = i })
      rex.bind("alt+cmd+" .. tostring(i), "trex_switch_group", { index = i })
    end
  end
end

function M.setup(opts)
  local config = Config.merge(opts)

  if type(rex) ~= "table" or type(rex.action) ~= "function" then
    return config
  end

  register_actions(config)
  register_bindings(config)

  return config
end

return M
