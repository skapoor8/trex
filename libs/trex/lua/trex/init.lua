local shortcuts = require("trex.shortcuts")
local worktree = require("trex.worktree")

local M = {}

M.shortcuts = shortcuts
M.worktree = worktree

M.defaults = {
  prefix = "ctrl+b",
  worktree_root = nil,
  override_new_tab = true,
  tab_nav = true,
  keys = {
    split_right = "v",
    split_down = "-",
    resize = "r",
    switch_tab = "t",
    new_tab = "c",
    close_tab = "shift+x",
    rename_tab = ",",
    switch_group = "s",
    prev_group = "[",
    next_group = "]",
    rename_group = "shift+4",
    collapse_session = "shift+,",
    expand_session = "shift+.",
    collapse_other_sessions = "o",
    new_worktree = "w",
    shortcuts = "shift+/",
    zoom = "z",
    close_pane = "x",
    next_tab = "n",
    prev_tab = "p",
    passthrough = false,
  },
}

local function merge_opts(opts)
  local config = {
    prefix = M.defaults.prefix,
    worktree_root = M.defaults.worktree_root,
    override_new_tab = M.defaults.override_new_tab,
    tab_nav = M.defaults.tab_nav,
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
    if opts.tab_nav ~= nil then
      config.tab_nav = opts.tab_nav
    end
    if type(opts.keys) == "table" then
      for k, v in pairs(opts.keys) do
        config.keys[k] = v
      end
    end
  end

  return config
end

local function rotate_to_active(items, active_idx)
  if not active_idx or active_idx <= 1 or active_idx > #items then
    return items
  end
  local rotated = {}
  for i = active_idx, #items do
    table.insert(rotated, items[i])
  end
  for i = 1, active_idx - 1 do
    table.insert(rotated, items[i])
  end
  return rotated
end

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

function M.setup(opts)
  local config = merge_opts(opts)

  if type(rex) ~= "table" or type(rex.action) ~= "function" then
    return config
  end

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
    args = {
      select = "string?",
    },
    run = function(_, args)
      return shortcuts.open(config, args)
    end,
  })

  rex.action({
    name = "trex_resize_mode",
    title = "Resize Panes",
    description = "Enter pane resize mode",
    category = "Pane",
    keywords = "trex resize pane",
    run = function()
      if type(rex.client) == "table" and type(rex.client.queue) == "function" then
        rex.client.queue("client.mode.enter", { name = "pane-resize" })
      end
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
      return worktree.create(ctx, args, config)
    end,
  })

  rex.action({
    name = "trex_switch_tab",
    title = "Switch Tab...",
    description = "Fuzzy-switch to a tab in the active session",
    category = "Tab",
    keywords = "trex tab switch window jump",
    args = {
      window_id = "string?",
    },
    run = function(_, args)
      if type(rex.session) ~= "table" or type(rex.session.view) ~= "function" then
        return nil
      end
      local view, err = rex.session.view({})
      if err ~= nil then
        error(err, 0)
      end
      if type(view) ~= "table" or type(view.windows) ~= "table" or #view.windows == 0 then
        return nil
      end

      local chosen = type(args) == "table" and args.window_id or nil
      if not chosen then
        if type(rex.ui) ~= "table" or type(rex.ui.pick) ~= "function" then
          return nil
        end
        local items = {}
        local active_idx = nil
        for i, win in ipairs(view.windows) do
          local label = (win.label and win.label ~= "" and win.label) or ("Tab " .. tostring(i))
          local is_active = win.window_id == view.active_window_id
          if is_active then
            active_idx = i
          end
          table.insert(items, {
            id = win.window_id,
            title = tostring(i) .. ": " .. label,
            detail = is_active and "active" or nil,
            icon = "terminal",
          })
        end
        chosen = rex.ui.pick({
          title = "Switch Tab",
          placeholder = "Filter tabs",
          items = rotate_to_active(items, active_idx),
        })
      end

      if not chosen then
        return nil
      end

      if type(rex.client) == "table" and type(rex.client.queue) == "function" then
        rex.client.queue("session.select", {
          session_id = view.session_id,
          window_id = chosen,
        })
      end
      return { session_id = view.session_id, window_id = chosen }
    end,
  })

  rex.action({
    name = "trex_switch_group",
    title = "Switch Session...",
    description = "Fuzzy-switch or jump by index to a session",
    category = "Session",
    keywords = "trex session group switch jump",
    args = {
      session_id = "string?",
      index = "integer?",
    },
    run = function(ctx, args)
      if type(rex.call) ~= "function" then
        return nil
      end
      local list, err = rex.call("session.list")
      if err ~= nil then
        error(err, 0)
      end
      local sessions = type(list) == "table" and list.sessions or nil
      if type(sessions) ~= "table" or #sessions == 0 then
        return nil
      end

      args = type(args) == "table" and args or {}
      local chosen = args.session_id
      if not chosen and type(args.index) == "number" then
        local target = sessions[args.index]
        if target then
          chosen = target.session_id
        else
          return nil
        end
      end

      if not chosen then
        if type(rex.ui) ~= "table" or type(rex.ui.pick) ~= "function" then
          return nil
        end
        local active_session_id = type(ctx) == "table" and ctx.session_id or nil
        local items = {}
        local active_idx = nil
        for i, sess in ipairs(sessions) do
          local label = (sess.label and sess.label ~= "" and sess.label)
            or ("Session " .. tostring(i))
          local is_active = active_session_id ~= nil and sess.session_id == active_session_id
          if is_active then
            active_idx = i
          end
          table.insert(items, {
            id = sess.session_id,
            title = tostring(i) .. ": " .. label,
            detail = is_active and "active" or nil,
            icon = "folder",
          })
        end
        chosen = rex.ui.pick({
          title = "Switch Session",
          placeholder = "Filter sessions",
          items = rotate_to_active(items, active_idx),
        })
      end

      if not chosen then
        return nil
      end

      if type(rex.client) == "table" and type(rex.client.queue) == "function" then
        rex.client.queue("session.select", { session_id = chosen })
      end
      return { session_id = chosen }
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
      args = type(args) == "table" and args or {}
      local cwd = args.cwd or worktree.focused_cwd(ctx)
      local root_override = args.worktree_root or config.worktree_root
      local info = cwd and worktree.inspect(cwd, root_override) or nil

      local function close_tab_ui()
        if args.close_ui ~= false then
          if type(rex.client) == "table" and type(rex.client.queue) == "function" then
            rex.client.queue("client.tab.close")
          end
        end
      end

      if not info or not info.is_managed then
        close_tab_ui()
        return { action = "tab", managed = false }
      end

      local mode = args.mode
      local force = args.force == true

      if not mode then
        if type(rex.ui) ~= "table" or type(rex.ui.pick) ~= "function" then
          return nil
        end
        local dirty_tag = info.is_dirty and ("dirty (" .. tostring(info.dirty_count) .. " files)")
          or "clean"
        mode = rex.ui.pick({
          title = "Close Worktree Tab (" .. info.branch .. ")",
          placeholder = "Choose close action",
          items = {
            {
              id = "tab",
              title = "Close tab only",
              subtitle = info.root,
              detail = dirty_tag,
              icon = "terminal",
            },
            {
              id = info.is_dirty and "worktree_force" or "worktree",
              title = info.is_dirty and "Force remove worktree & close tab"
                or "Remove worktree & close tab",
              subtitle = "Keep branch " .. info.branch,
              detail = dirty_tag,
              icon = "branch",
            },
            {
              id = info.is_dirty and "worktree_and_branch_force" or "worktree_and_branch",
              title = info.is_dirty and "Force remove worktree, branch & close tab"
                or "Remove worktree, branch & close tab",
              subtitle = "Delete branch " .. info.branch,
              detail = dirty_tag,
              icon = "branch",
            },
          },
        })
      end

      if not mode then
        return nil
      end

      if mode == "tab" then
        close_tab_ui()
        return { action = "tab", managed = true, path = info.root }
      end

      if mode == "worktree_force" then
        mode = "worktree"
        force = true
      elseif mode == "worktree_and_branch_force" then
        mode = "worktree_and_branch"
        force = true
      end

      local rm_result = worktree.remove(info, {
        force = force,
        delete_branch = (mode == "worktree_and_branch"),
      })
      close_tab_ui()
      return {
        action = mode,
        managed = true,
        removed_path = rm_result.removed_path,
        deleted_branch = rm_result.deleted_branch,
      }
    end,
  })

  rex.action({
    name = "trex_new_tab",
    title = "New Tab...",
    description = "Choose between creating a git worktree tab or a plain terminal tab",
    category = "Tab",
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
          title = "New Tab",
          placeholder = "Choose tab type",
          items = {
            {
              id = "worktree",
              title = "New git worktree...",
              subtitle = "Create a git worktree and open a tab in this session",
              icon = "branch",
            },
            {
              id = "tab",
              title = "Plain terminal tab",
              subtitle = "Open a blank shell tab in this session",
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

    if type(rex.mode) == "function" then
      rex.mode("leader", { exclusive = true })
    end
    rex.bind(prefix, "client.mode.enter", { name = "leader", once = true })

    -- Panes
    bind_mode("leader", keys.split_right, "pane.split.right")
    bind_mode("leader", keys.split_down, "pane.split.down")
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

    -- Tabs and worktrees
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

  return config
end

return M
