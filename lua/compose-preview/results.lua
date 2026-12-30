local M = {}

M.NO_TOOLING = 'androidx.compose.ui:ui-tooling is not on the class path of this variant. '
  .. 'Previews need it, and it is usually declared with debugImplementation: render a variant that has it'

local TOOLING_CLASS = 'androidx.compose.ui.tooling.ComposeViewAdapter'

local function value(raw)
  if raw == nil or raw == vim.NIL then
    return nil
  end
  return raw
end

local function strip_html(text)
  local stripped = tostring(text):gsub('<[^>]*>', '')
  return vim.trim(stripped:gsub('%s*%(Details%)%s*$', ''))
end

local function normalize_problems(raw)
  local problems = {}

  for _, problem in ipairs(value(raw) or {}) do
    local message = value(problem.html)
    table.insert(problems, {
      message = message and strip_html(message) or nil,
      stack_trace = value(problem.stackTrace),
    })
  end

  return problems
end

local function present(text)
  if text and text ~= '' then
    return text
  end
  return nil
end

local function normalize_error(raw)
  local err = value(raw)
  if not err then
    return nil
  end

  local problems = normalize_problems(err.problems)
  local missing_classes = value(err.missingClasses) or {}
  local message = present(value(err.message)) or (problems[1] and present(problems[1].message))

  if not message and vim.list_contains(missing_classes, TOOLING_CLASS) then
    message = M.NO_TOOLING
  elseif not message and #missing_classes > 0 then
    message = 'classes could not be loaded'
  end

  return {
    status = value(err.status),
    message = message or present(value(err.status)),
    stack_trace = present(value(err.stackTrace)),
    problems = problems,
    missing_classes = missing_classes,
  }
end

local function normalize_preview(raw)
  local err = normalize_error(raw.error)

  return {
    preview_id = value(raw.previewId),
    method_fqn = value(raw.methodFQN),
    image_path = value(raw.imagePath),
    error = err,
    ok = err == nil,
  }
end

local function class_of(method_fqn)
  return method_fqn and method_fqn:match('^(.*)%.[^.]+$')
end

local function names(text, prefix, class, suffix)
  local needle = prefix .. class .. suffix
  local from, to = (text or ''):find(needle, 1, true)
  if not from then
    return false
  end
  return suffix ~= '' or not text:sub(to + 1, to + 1):match('[%w_.$]')
end

local function not_found(err, class)
  return names(err.stack_trace, 'ClassNotFoundException: ', class, '')
    or names(err.message, "Class '", class, "' could not be found")
end

function M.is_empty_image(path)
  local file = io.open(path, 'rb')
  if not file then
    return false
  end
  local header = file:read(24)
  file:close()

  if not header or #header < 24 or header:sub(1, 8) ~= '\137PNG\r\n\26\n' then
    return false
  end
  return header:sub(17, 24) == '\0\0\0\1\0\0\0\1'
end

function M.mark_unloaded(results, is_empty)
  local errors = {}

  for _, preview in ipairs(results.previews or {}) do
    local class = class_of(preview.method_fqn)
    if class and not preview.ok and preview.error and not errors[class] and not_found(preview.error, class) then
      errors[class] = preview.error
    end
  end

  for _, preview in ipairs(results.previews or {}) do
    local err = errors[class_of(preview.method_fqn) or '']
    if err and preview.ok and preview.image_path and is_empty(preview.image_path) then
      preview.ok = false
      preview.error = err
    end
  end

  return results
end

function M.parse(json)
  local ok, decoded = pcall(vim.json.decode, json)
  if not ok then
    return nil, tostring(decoded)
  end
  if type(decoded) ~= 'table' then
    return nil, 'top level of results.json is not an object'
  end

  local previews = {}
  for _, raw in ipairs(value(decoded.screenshotResults) or {}) do
    table.insert(previews, normalize_preview(raw))
  end

  return {
    global_error = value(decoded.globalError),
    previews = previews,
  }
end

return M
