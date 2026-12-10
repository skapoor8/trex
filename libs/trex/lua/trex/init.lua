local shortcuts = require("trex.shortcuts")
local worktree = require("trex.worktree")

local M = {}

M.shortcuts = shortcuts
M.worktree = worktree

M.defaults = {
  prefix = "ctrl+b",
  worktree_root = nil,
  override_new_tab = true,
  keys = {
    split_right = "v",
    split_down = "-",
    new_tab = "c",
    new_worktree = "w",
    shortcuts = "shift+/",
    zoom = "z",
    close_pane = "x",
    next_tab = "n",
    prev_tab = "p",
    passthrough = true,
  },
}

local function merge_opts(opts)
  local config = {
    prefix = M.defaults.prefix,
    worktree_root = M.defaults.worktree_root,
    override_new_tab = M.defaults.override_new_tab,
    keys = {},
  }
  for k, v in pairs(M.defaults.keys) do
    config.keys[k] = v
  end

  if type(opts) == "table" then
    if opts.prefix ~= nil then
      config.prefix = opts.prefix
    end
    if opts.worktree_root ~= nil then
      config.worktree_root = opts.worktree_root
    end
    if opts.override_new_tab ~= nil then
      config.override_new_tab = opts.override_new_tab
    end
    if type(opts.keys) == "table" then
      for k, v in pairs(opts.keys) do
        config.keys[k] = v
      end
    end
  end

  return config
end

local function bind_sequence(prefix, key, action, args)
  if not key or key == false then
    return
  end
  if args ~= nil then
    rex.bind(prefix .. ">" .. key, action, args)
  else
    rex.bind(prefix .. ">" .. key, action)
  end
end

function M.setup(opts)
  local config = merge_opts(opts)

  if type(rex) ~= "table" or type(rex.action) ~= "function" then
    return config
  end

  rex.action({
    name = "trex_ping",
    title = "trex: Ping",
    category = "trex",
    run = function()
      return "pong"
    end,
  })

  rex.action({
    name = "trex_shortcuts",
    title = "trex: Shortcuts",
    description = "Show configured trex keyboard shortcuts and run one",
    category = "trex",
    keywords = "trex shortcuts help keymap",
    args = {
      select = "string?",
    },
    run = function(_, args)
      return shortcuts.open(config, args)
    end,
  })

  rex.action({
    name = "trex_new_worktree",
    title = "trex: New Git Worktree",
    description = "Create a git worktree and open a new tab in the active session",
    category = "trex",
    keywords = "trex worktree git branch tab",
    args = {
      repo = "string?",
      branch = "string?",
      base = "string?",
      worktree_root = "string?",
      open_tab = "boolean?",
    },
    run = function(ctx, args)
      return worktree.create(ctx, args, config)
    end,
  })

  rex.action({
    name = "trex_new_tab",
    title = "trex: New Tab or Worktree",
    description = "Choose between creating a git worktree tab or a plain terminal tab",
    category = "trex",
    keywords = "trex tab worktree new",
    args = {
      choice = "string?",
    },
    run = function(_, args)
      local choice = type(args) == "table" and args.choice or nil
      if not choice then
        if type(rex.ui) ~= "table" or type(rex.ui.pick) ~= "function" then
          return nil
        end
        choice = rex.ui.pick({
          title = "New Tab in Group",
          placeholder = "Choose tab type",
          items = {
            {
              id = "worktree",
              title = "New git worktree...",
              subtitle = "Create a git worktree and open a tab in this group",
              icon = "branch",
            },
            {
              id = "tab",
              title = "Plain terminal tab",
              subtitle = "Open a blank shell tab in this group",
              icon = "terminal",
            },
          },
        })
      end

      if choice == "worktree" then
        local result, err = rex.invoke("trex_new_worktree")
        if err ~= nil then
          error(err, 0)
        end
        return result
      elseif choice == "tab" then
        if type(rex.client) == "table" and type(rex.client.queue) == "function" then
          rex.client.queue("client.tab.new")
        end
        return { queued = "client.tab.new" }
      end

      return nil
    end,
  })

  if type(rex.bind) == "function" then
    local prefix = config.prefix
    local keys = config.keys

    if type(rex.bindings) == "function" and type(rex.unbind) == "function" then
      for _, binding in ipairs(rex.bindings({ key = prefix })) do
        if not binding.mode then
          rex.unbind(binding)
        end
      end
    end

    bind_sequence(prefix, keys.split_right, "pane.split.right")
    bind_sequence(prefix, keys.split_down, "pane.split.down")
    bind_sequence(prefix, keys.new_tab, "trex_new_tab")
    bind_sequence(prefix, keys.new_worktree, "trex_new_worktree")
    bind_sequence(prefix, keys.shortcuts, "trex_shortcuts")
    bind_sequence(prefix, keys.zoom, "pane.zoom")
    bind_sequence(prefix, keys.close_pane, "pane.close")
    bind_sequence(prefix, keys.next_tab, "client.tab.next")
    bind_sequence(prefix, keys.prev_tab, "client.tab.previous")

    if keys.passthrough then
      bind_sequence(prefix, prefix, "pane.send_key", { key = prefix })
    end

    if config.override_new_tab then
      rex.bind("cmd+t", "trex_new_tab")
    end
  end

  return config
end

return M
