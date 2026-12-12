package.path = "./lua/?.lua;./lua/?/init.lua;./tests/?.lua;" .. package.path

local spec = require("spec_helper")
local describe, before_each, it = spec.describe, spec.before_each, spec.it

local Path = require("trex.utils.path")
local Git = require("trex.utils.git")
local Component = require("trex.ui.component")
local Shortcuts = require("trex.ui.shortcuts")
local Switchers = require("trex.ui.switchers")
local NewTab = require("trex.ui.new_tab")
local CloseTab = require("trex.ui.close_tab")
local WorktreeService = require("trex.services.worktree_service")
local trex = require("trex")

describe("When normalizing worktree paths and branch slugs", function()
  -- tests ---------------------------------------------------------------------

  it("Sanitizes slashes, spaces, and punctuation into safe directory names", function()
    -- Arrange / Act / Assert
    assert(Git.sanitize_branch("feature/herdr-basics") == "feature-herdr-basics")
    assert(Git.sanitize_branch("  fix/foo bar!! ") == "fix-foo-bar")
  end)

  it("Falls back to default_worktree_root when worktree_root is blank", function()
    -- Arrange / Act
    local explicit = Git.worktree_path("/tmp/wt/", "trex", "feature/herdr-basics")
    local blank = Git.worktree_path("   ", "trex", "feature/herdr-basics")

    -- Assert
    assert(explicit == "/tmp/wt/trex/feature-herdr-basics")
    assert(blank == Git.default_worktree_root() .. "/trex/feature-herdr-basics")
  end)

  it("Matches only paths strictly inside the configured root boundary", function()
    -- Arrange / Act / Assert
    assert(Path.is_under_root("/tmp/wt/repo/branch", "/tmp/wt") == true)
    assert(Path.is_under_root("/tmp/wt-other/repo/branch", "/tmp/wt") == false)
  end)
end)

describe("When building and rotating picker lists", function()
  -- tests ---------------------------------------------------------------------

  it("Rotates tab items so the active tab is first while preserving 1-based numbers", function()
    -- Arrange
    local windows = {
      { window_id = "w-1", label = "one" },
      { window_id = "w-2", label = "two" },
      { window_id = "w-3", label = "three" },
    }

    -- Act
    local items = Switchers.build_tab_items(windows, "w-2")

    -- Assert
    assert(items[1].id == "w-2" and items[1].title == "2: two" and items[1].detail == "active")
    assert(items[2].id == "w-3" and items[2].title == "3: three")
    assert(items[3].id == "w-1" and items[3].title == "1: one")
  end)

  it("Rotates session items so the active session is first", function()
    -- Arrange
    local sessions = {
      { session_id = "s-1", label = "alpha" },
      { session_id = "s-2", label = "beta" },
      { session_id = "s-3", label = "gamma" },
    }

    -- Act
    local items = Switchers.build_session_items(sessions, "s-3")

    -- Assert
    assert(items[1].id == "s-3" and items[1].title == "3: gamma" and items[1].detail == "active")
    assert(items[2].id == "s-1" and items[3].id == "s-2")
  end)
end)

describe("When running UI components via Component.define", function()
  -- fixtures ------------------------------------------------------------------

  local ui_pick_result
  local ui_pick_calls

  before_each(function()
    ui_pick_result = "picked"
    ui_pick_calls = 0
    _G.rex = {
      ui = {
        pick = function()
          ui_pick_calls = ui_pick_calls + 1
          return ui_pick_result
        end,
      },
    }
  end)

  -- tests ---------------------------------------------------------------------

  it("Uses bypass to skip rex.ui and invoke on_select directly", function()
    -- Arrange
    local comp = Component.define({
      bypass = function(props)
        return props.direct
      end,
      render = function()
        return { kind = "pick", title = "Test", items = {} }
      end,
      on_select = function(val)
        return "selected:" .. val
      end,
    })

    -- Act
    local result = comp.run({ direct = "fast" })

    -- Assert
    assert(result == "selected:fast")
    assert(ui_pick_calls == 0)
  end)

  it("Invokes on_cancel when rex.ui returns nil and on_unavailable when headless", function()
    -- Arrange
    local comp = Component.define({
      render = function()
        return { kind = "pick", title = "Test", items = {} }
      end,
      on_select = function(val)
        return "selected:" .. val
      end,
      on_cancel = function()
        return "cancelled"
      end,
      on_unavailable = function()
        return "headless"
      end,
    })

    -- Act
    ui_pick_result = nil
    local cancelled = comp.run({})
    _G.rex = nil
    local headless = comp.run({})

    -- Assert
    assert(cancelled == "cancelled")
    assert(headless == "headless")
  end)

  it("Renders pure view specs for Shortcuts, NewTab, and CloseWorktree without rex.ui", function()
    -- Arrange
    _G.rex = nil
    local entries = Shortcuts.build_entries(trex.defaults)

    -- Act
    local shortcuts_view = Shortcuts.ShortcutsMenu.render({ entries = entries })
    local new_tab_view = NewTab.NewTabMenu.render({})
    local close_dirty_view = CloseTab.CloseWorktreeMenu.render({
      info = {
        root = "/tmp/wt/trex/feat",
        branch = "feat",
        is_dirty = true,
        dirty_count = 2,
      },
    })

    -- Assert
    assert(shortcuts_view.kind == "pick" and shortcuts_view.title == "Shortcuts")
    assert(#shortcuts_view.items == #entries)
    assert(new_tab_view.kind == "pick" and new_tab_view.items[1].id == "worktree")
    assert(close_dirty_view.kind == "pick")
    assert(close_dirty_view.items[2].id == "worktree_force")
    assert(close_dirty_view.items[3].id == "worktree_and_branch_force")
  end)
end)

describe("When opening a worktree tab via WorktreeService", function()
  -- fixtures ------------------------------------------------------------------

  local queued_actions

  before_each(function()
    queued_actions = {}
    _G.rex = {
      layout = {
        block = function(def)
          return { block = def }
        end,
      },
      session = {
        new_window = function()
          return { window_id = "w-new" }, nil
        end,
        view = function()
          return { session_id = "s-active" }, nil
        end,
      },
      client = {
        queue = function(action, args)
          table.insert(queued_actions, { action = action, args = args })
        end,
      },
    }
  end)

  -- tests ---------------------------------------------------------------------

  it("Queues session.select for the new window so the Rex client focuses it immediately", function()
    -- Arrange / Act
    local window_id =
      WorktreeService.open_tab({ session_id = "s-1" }, "feature/demo", "/tmp/wt/demo")

    -- Assert
    assert(window_id == "w-new")
    assert(#queued_actions == 1)
    assert(queued_actions[1].action == "session.select")
    assert(queued_actions[1].args.session_id == "s-1")
    assert(queued_actions[1].args.window_id == "w-new")
  end)
end)

describe("When configuring trex via setup", function()
  -- fixtures ------------------------------------------------------------------

  local registered_actions
  local registered_bindings
  local registered_modes
  local queued_actions
  local last_pick

  before_each(function()
    registered_actions = {}
    registered_bindings = {}
    registered_modes = {}
    queued_actions = {}
    last_pick = nil

    _G.rex = {
      action = function(def)
        registered_actions[def.name] = def
      end,
      bind = function(key, action, args)
        registered_bindings[key] = { action = action, args = args }
      end,
      mode = function(name, opts)
        registered_modes[name] = opts or {}
      end,
      client = {
        queue = function(action, args)
          table.insert(queued_actions, { action = action, args = args })
        end,
      },
      invoke = function(name, args)
        local def = registered_actions[name]
        if not def then
          return nil, "unknown action: " .. tostring(name)
        end
        return def.run({}, args or {}), nil
      end,
      ui = {
        pick = function(def)
          last_pick = def
          return def.items[1].id
        end,
      },
      session = {
        view = function()
          return {
            session_id = "s-1",
            active_window_id = "w-2",
            windows = {
              { window_id = "w-1", label = "one" },
              { window_id = "w-2", label = "two" },
            },
          }
        end,
      },
      call = function(method)
        if method == "session.list" then
          return {
            sessions = {
              { session_id = "s-1", label = "alpha" },
              { session_id = "s-2", label = "beta" },
            },
          }
        end
        return nil
      end,
    }
  end)

  -- tests ---------------------------------------------------------------------

  it("Binds leader and pane-resize modes without mutating defaults", function()
    -- Arrange / Act
    local config = trex.setup({ prefix = "ctrl+a", override_new_tab = true })

    -- Assert
    assert(config.prefix == "ctrl+a")
    assert(trex.defaults.prefix == "ctrl+b")
    assert(registered_modes["leader"].exclusive == true)
    assert(registered_modes["pane-resize"].exclusive == true)
    assert(registered_bindings["ctrl+a"].action == "client.mode.enter")
    assert(registered_bindings["leader/v"].action == "pane.split.right")
    assert(registered_bindings["leader/-"].action == "pane.split.down")
    assert(registered_bindings["leader/h"].action == "pane.focus.left")
    assert(registered_bindings["leader/j"].action == "pane.focus.down")
    assert(registered_bindings["leader/k"].action == "pane.focus.up")
    assert(registered_bindings["leader/l"].action == "pane.focus.right")
    assert(registered_bindings["leader/r"].action == "trex_resize_mode")
    assert(registered_bindings["leader/t"].action == "trex_switch_tab")
    assert(registered_bindings["leader/c"].action == "trex_new_tab")
    assert(registered_bindings["leader/shift+x"].action == "trex_close_tab")
    assert(registered_bindings["leader/,"].action == "client.tab.rename")
    assert(registered_bindings["leader/s"].action == "trex_switch_group")
    assert(registered_bindings["leader/["].action == "session.previous")
    assert(registered_bindings["leader/]"].action == "session.next")
    assert(registered_bindings["leader/shift+4"].action == "session.rename")
    assert(registered_bindings["leader/shift+,"].action == "session.collapse")
    assert(registered_bindings["leader/shift+."].action == "session.expand")
    assert(registered_bindings["leader/o"].action == "session.collapse_others")
    assert(registered_bindings["leader/w"].action == "trex_new_worktree")
    assert(registered_bindings["leader/shift+/"].action == "trex_shortcuts")
    assert(registered_bindings["leader/ctrl+a"] == nil)
    assert(registered_bindings["cmd+t"].action == "trex_new_tab")
    assert(registered_bindings["shift+cmd+["].action == "client.tab.previous")
    assert(registered_bindings["shift+cmd+]"].action == "client.tab.next")
    assert(registered_bindings["alt+cmd+up"].action == "session.previous")
    assert(registered_bindings["alt+cmd+down"].action == "session.next")
    assert(registered_bindings["cmd+1"].args.index == 1)
    assert(registered_bindings["alt+cmd+1"].args.index == 1)
  end)

  it("Dispatches shortcuts, new tab, and rotated tab/session switchers cleanly", function()
    -- Arrange
    trex.setup()

    -- Act
    local ping = registered_actions.trex_shortcuts.run({}, { select = "trex_ping" })
    local new_tab = registered_actions.trex_new_tab.run({}, { choice = "tab" })
    local tab_pick = registered_actions.trex_switch_tab.run({}, {})
    local sess_pick = registered_actions.trex_switch_group.run({ session_id = "s-2" }, {})
    local sess_idx = registered_actions.trex_switch_group.run({}, { index = 1 })

    -- Assert
    assert(ping == "pong")
    assert(new_tab.queued == "client.tab.new")
    assert(tab_pick.window_id == "w-2")
    assert(last_pick.items[1].id == "s-2")
    assert(sess_pick.session_id == "s-2")
    assert(sess_idx.session_id == "s-1")
  end)
end)

spec.finish()
