local PickerModel = require("trex.models.picker")
local NavigationService = require("trex.services.navigation_service")

local M = {}

function M.open(config, args)
  local entries = PickerModel.build_shortcut_entries(config)
  local selected = type(args) == "table" and args.select or nil

  if not selected then
    if type(rex) ~= "table" or type(rex.ui) ~= "table" or type(rex.ui.pick) ~= "function" then
      return nil
    end
    selected = rex.ui.pick({
      title = "Shortcuts",
      placeholder = "Filter shortcuts",
      items = PickerModel.to_pick_items(entries),
    })
  end

  if not selected then
    return nil
  end

  local selected_args = nil
  for _, entry in ipairs(entries) do
    if entry.id == selected then
      selected_args = entry.args
      break
    end
  end

  return NavigationService.invoke_action(selected, selected_args)
end

return M
