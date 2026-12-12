local M = {}

local function present_ui(view)
  if type(view) ~= "table" then
    return nil, false
  end
  if type(rex) ~= "table" or type(rex.ui) ~= "table" then
    return nil, false
  end

  local prompt = nil
  if view.kind == "pick" then
    prompt = rex.ui.pick
  elseif view.kind == "input" then
    prompt = rex.ui.input
  else
    error("Unknown UI component kind: " .. tostring(view.kind), 0)
  end

  if type(prompt) ~= "function" then
    return nil, false
  end

  local opts = {}
  for k, v in pairs(view) do
    if k ~= "kind" then
      opts[k] = v
    end
  end

  return prompt(opts), true
end

function M.define(spec)
  assert(type(spec) == "table", "Component spec must be a table")
  assert(type(spec.render) == "function", "Component spec requires render(props)")

  local component = {
    name = spec.name,
    prepare = spec.prepare,
    bypass = spec.bypass,
    render = spec.render,
    on_select = spec.on_select,
    on_cancel = spec.on_cancel,
    on_unavailable = spec.on_unavailable,
  }

  function component.run(props)
    props = type(props) == "table" and props or {}
    if type(spec.prepare) == "function" then
      props = spec.prepare(props)
      if props == nil then
        return nil
      end
    end

    local value = nil
    if type(spec.bypass) == "function" then
      value = spec.bypass(props)
    end

    if value == nil then
      local view = spec.render(props)
      if view == nil then
        if type(spec.on_cancel) == "function" then
          return spec.on_cancel(props)
        end
        return nil
      end

      local available
      value, available = present_ui(view)
      if not available then
        if type(spec.on_unavailable) == "function" then
          return spec.on_unavailable(props)
        end
        if type(spec.on_cancel) == "function" then
          return spec.on_cancel(props)
        end
        return nil
      end
    end

    if value == nil then
      if type(spec.on_cancel) == "function" then
        return spec.on_cancel(props)
      end
      return nil
    end

    if type(spec.on_select) == "function" then
      return spec.on_select(value, props)
    end

    return value
  end

  return component
end

return M
