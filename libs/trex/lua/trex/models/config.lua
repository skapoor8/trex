local M = {}

M.defaults = {
  prefix = "ctrl+b",
  worktree_root = nil,
  override_new_tab = true,
  tab_nav = true,
  keys = {
    split_right = "v",
    split_down = "-",
    focus_left = "h",
    focus_down = "j",
    focus_up = "k",
    focus_right = "l",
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

function M.merge(opts)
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

return M
