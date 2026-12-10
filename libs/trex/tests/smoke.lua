package.path = "./lua/?.lua;./lua/?/init.lua;" .. package.path

local registered_actions = {}
local registered_bindings = {}
local queued_actions = {}
local invoked_actions = {}

_G.rex = {
  action = function(spec)
    registered_actions[spec.name] = spec
  end,
  bind = function(key, action, args)
    registered_bindings[key] = { action = action, args = args }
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
  registered_bindings["ctrl+a>v"].action == "pane.split.right",
  "expected v split right binding"
)
assert(registered_bindings["ctrl+a>-"].action == "pane.split.down", "expected - split down binding")
assert(
  registered_bindings["ctrl+a>shift+/"].action == "trex_shortcuts",
  "expected shift+/ shortcuts binding"
)
assert(registered_bindings["ctrl+a>c"].action == "trex_new_tab", "expected c new tab binding")
assert(
  registered_bindings["ctrl+a>w"].action == "trex_new_worktree",
  "expected w new worktree binding"
)
assert(
  registered_bindings["ctrl+a>ctrl+a"].action == "pane.send_key",
  "expected prefix passthrough binding"
)
assert(registered_bindings["ctrl+a>ctrl+a"].args.key == "ctrl+a", "expected passthrough key arg")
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

print("smoke ok")
