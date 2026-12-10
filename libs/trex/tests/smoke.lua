package.path = "./lua/?.lua;./lua/?/init.lua;" .. package.path

local registered_actions = {}
local registered_bindings = {}
local registered_modes = {}
local queued_actions = {}
local invoked_actions = {}

_G.rex = {
  action = function(spec)
    registered_actions[spec.name] = spec
  end,
  bind = function(key, action, args)
    registered_bindings[key] = { action = action, args = args }
  end,
  mode = function(name, opts)
    registered_modes[name] = opts
  end,
  client = {
    queue = function(action, args)
      table.insert(queued_actions, { action = action, args = args })
    end,
  },
  invoke = function(name, args)
    table.insert(invoked_actions, { name = name, args = args })
    local spec = registered_actions[name]
    if not spec then
      return nil, "unknown action: " .. tostring(name)
    end
    return spec.run({}, args or {}), nil
  end,
}

local trex = require("trex")

-- Given custom setup options, defaults remain untouched and key sequences bind cleanly
local config = trex.setup({ prefix = "ctrl+a", override_new_tab = true })

assert(config.prefix == "ctrl+a", "expected custom prefix to override default")
assert(trex.defaults.prefix == "ctrl+b", "expected defaults.prefix to remain unchanged")

assert(registered_actions.trex_ping ~= nil, "expected trex_ping action")
assert(registered_actions.trex_shortcuts ~= nil, "expected trex_shortcuts action")
assert(registered_actions.trex_new_tab ~= nil, "expected trex_new_tab action")
assert(registered_actions.trex_new_worktree ~= nil, "expected trex_new_worktree action")

assert(registered_actions.trex_ping.run() == "pong", "expected trex_ping to return pong")

assert(
  registered_bindings["ctrl+a"].action == "client.mode.enter",
  "expected prefix to enter trex mode"
)
assert(
  registered_bindings["ctrl+a"].args.name == "leader"
    and registered_bindings["ctrl+a"].args.once == true,
  "expected prefix to enter one-shot leader mode"
)
assert(
  registered_modes["leader"] and registered_modes["leader"].exclusive == true,
  "expected leader mode to be exclusive"
)
assert(
  registered_bindings["leader/v"].action == "pane.split.right",
  "expected v split right binding"
)
assert(registered_bindings["leader/-"].action == "pane.split.down", "expected - split down binding")
assert(
  registered_bindings["leader/r"].action == "trex_resize_mode",
  "expected r resize mode binding"
)
assert(
  registered_modes["pane-resize"] and registered_modes["pane-resize"].exclusive == true,
  "expected pane-resize mode to be exclusive"
)
assert(
  registered_bindings["pane-resize/h"].action == "pane.resize",
  "expected pane-resize/h binding"
)
assert(
  registered_bindings["pane-resize/="].action == "pane.balance",
  "expected pane-resize/= balance binding"
)
assert(
  registered_bindings["leader/shift+/"].action == "trex_shortcuts",
  "expected shift+/ shortcuts binding"
)
assert(registered_bindings["leader/t"].action == "trex_switch_tab", "expected t switch tab binding")
assert(registered_bindings["leader/c"].action == "trex_new_tab", "expected c new tab binding")
assert(
  registered_bindings["leader/shift+x"].action == "trex_close_tab",
  "expected shift+x close tab binding"
)
assert(
  registered_bindings["leader/,"].action == "client.tab.rename",
  "expected , rename tab binding"
)
assert(
  registered_bindings["leader/s"].action == "trex_switch_group",
  "expected s switch group binding"
)
assert(
  registered_bindings["leader/["].action == "session.previous",
  "expected [ previous group binding"
)
assert(registered_bindings["leader/]"].action == "session.next", "expected ] next group binding")
assert(
  registered_bindings["leader/shift+4"].action == "session.rename",
  "expected shift+4 rename group binding"
)
assert(
  registered_bindings["leader/shift+,"].action == "session.collapse",
  "expected shift+, collapse session binding"
)
assert(
  registered_bindings["leader/shift+."].action == "session.expand",
  "expected shift+. expand session binding"
)
assert(
  registered_bindings["leader/o"].action == "session.collapse_others",
  "expected o collapse other sessions binding"
)
assert(
  registered_bindings["alt+cmd+1"].action == "trex_switch_group"
    and registered_bindings["alt+cmd+1"].args.index == 1,
  "expected alt+cmd+1 group jump binding"
)
assert(
  registered_bindings["shift+cmd+["].action == "client.tab.previous",
  "expected shift+cmd+[ previous tab binding"
)
assert(
  registered_bindings["shift+cmd+]"].action == "client.tab.next",
  "expected shift+cmd+] next tab binding"
)
assert(
  registered_bindings["alt+cmd+up"].action == "session.previous",
  "expected alt+cmd+up previous group binding"
)
assert(
  registered_bindings["alt+cmd+down"].action == "session.next",
  "expected alt+cmd+down next group binding"
)
assert(
  registered_bindings["cmd+1"].action == "client.tab.goto"
    and registered_bindings["cmd+1"].args.index == 1,
  "expected cmd+1 tab goto binding"
)
assert(
  registered_bindings["leader/w"].action == "trex_new_worktree",
  "expected w new worktree binding"
)
assert(registered_bindings["leader/ctrl+a"] == nil, "expected passthrough disabled by default")
assert(registered_bindings["cmd+t"].action == "trex_new_tab", "expected cmd+t override binding")

-- Given trex_shortcuts with select="trex_ping", it invokes trex_ping and returns pong
local shortcut_res = registered_actions.trex_shortcuts.run({}, { select = "trex_ping" })
assert(shortcut_res == "pong", "expected trex_shortcuts to invoke trex_ping")

-- Given trex_new_tab with choice="tab", it queues client.tab.new
local tab_res = registered_actions.trex_new_tab.run({}, { choice = "tab" })
assert(
  tab_res.queued == "client.tab.new",
  "expected trex_new_tab choice=tab to queue client.tab.new"
)
assert(
  #queued_actions == 1 and queued_actions[1].action == "client.tab.new",
  "expected queued client.tab.new"
)

-- Given branch names with slashes and punctuation, worktree.sanitize_branch produces safe directory names
assert(trex.worktree.sanitize_branch("feature/herdr-basics") == "feature-herdr-basics")
assert(trex.worktree.sanitize_branch("  fix/foo bar!! ") == "fix-foo-bar")
assert(
  trex.worktree.worktree_path("/tmp/wt/", "trex", "feature/herdr-basics")
    == "/tmp/wt/trex/feature-herdr-basics"
)
assert(
  trex.worktree.worktree_path("   ", "trex", "feature/herdr-basics")
    == trex.worktree.default_root() .. "/trex/feature-herdr-basics"
)
assert(trex.worktree.is_under_root("/tmp/wt/repo/branch", "/tmp/wt") == true)
assert(trex.worktree.is_under_root("/tmp/wt-other/repo/branch", "/tmp/wt") == false)

-- Given active tab/group is not first, pickers rotate items so active is highlighted first
local last_pick = nil
_G.rex.ui = {
  pick = function(spec)
    last_pick = spec
    return spec.items[1].id
  end,
}
_G.rex.session = {
  view = function()
    return {
      session_id = "s-1",
      active_window_id = "w-2",
      windows = {
        { window_id = "w-1", label = "one" },
        { window_id = "w-2", label = "two" },
        { window_id = "w-3", label = "three" },
      },
    }
  end,
}
_G.rex.call = function(method)
  if method == "session.list" then
    return {
      sessions = {
        { session_id = "s-1", label = "alpha" },
        { session_id = "s-2", label = "beta" },
        { session_id = "s-3", label = "gamma" },
      },
    }
  end
  return nil
end

local tab_pick_res = registered_actions.trex_switch_tab.run({}, {})
assert(last_pick.items[1].id == "w-2" and last_pick.items[1].title == "2: two")
assert(last_pick.items[2].id == "w-3" and last_pick.items[3].id == "w-1")
assert(tab_pick_res.window_id == "w-2")

local grp_pick_res = registered_actions.trex_switch_group.run({ session_id = "s-3" }, {})
assert(last_pick.items[1].id == "s-3" and last_pick.items[1].title == "3: gamma")
assert(last_pick.items[2].id == "s-1" and last_pick.items[3].id == "s-2")
assert(grp_pick_res.session_id == "s-3")

local grp_idx_res = registered_actions.trex_switch_group.run({}, { index = 2 })
assert(grp_idx_res.session_id == "s-2")

-- Given worktree.create opens a new tab, it queues session.select to focus the new tab in the client
local orig_exec = _G.rex.exec
local orig_layout = _G.rex.layout
_G.rex.exec = function(argv)
  local cmd = table.concat(argv, " ")
  if string.find(cmd, "--show-toplevel", 1, true) then
    return { ok = true, stdout = "/tmp/fake-repo\n", stderr = "" }
  elseif string.find(cmd, "--git-common-dir", 1, true) then
    return { ok = true, stdout = ".git\n", stderr = "" }
  elseif string.find(cmd, "show-ref", 1, true) then
    return { ok = false, stdout = "", stderr = "" }
  end
  return { ok = true, stdout = "", stderr = "" }
end
_G.rex.layout = {
  block = function(spec)
    return spec
  end,
}
_G.rex.session.new_window = function()
  return { window_id = "w-new-wt" }, nil
end

local before_queued = #queued_actions
local wt_res = trex.worktree.create(
  { session_id = "s-1" },
  { repo = "/tmp/fake-repo", branch = "feature/focus-tab", worktree_root = "/tmp/wt" },
  {}
)
assert(wt_res.window_id == "w-new-wt", "expected new window_id from worktree.create")
assert(#queued_actions == before_queued + 1, "expected session.select to be queued")
assert(queued_actions[#queued_actions].action == "session.select")
assert(queued_actions[#queued_actions].args.session_id == "s-1")
assert(queued_actions[#queued_actions].args.window_id == "w-new-wt")
_G.rex.exec = orig_exec
_G.rex.layout = orig_layout

print("smoke ok")
