local kotlin = require('compose-preview.kotlin')
local multipreview = require('compose-preview.multipreview')

local M = {}

local function last_segment(path)
  return path:match('([^.]+)$')
end

local function parse_arguments(arguments)
  local params = {}

  for _, argument in ipairs(arguments or {}) do
    if argument.key then
      params[argument.key] = argument.string or argument.value
    end
  end

  return params
end

local function annotation_entries(annotations, imports)
  local entries = {}

  for _, annotation in ipairs(annotations) do
    local path = annotation.path
    local fqn = path:find('.', 1, true) and path or imports[path]
    table.insert(entries, {
      written = last_segment(path),
      name = last_segment(fqn or path),
      fqn = fqn,
      arguments = annotation.arguments,
    })
  end

  return entries
end

local NEVER_PREVIEWS = {
  CheckResult = true,
  ComposableInferredTarget = true,
  ComposableOpenTarget = true,
  ComposableTarget = true,
  Deprecated = true,
  DisallowComposableCalls = true,
  ExplicitGroupsComposable = true,
  Immutable = true,
  JvmName = true,
  JvmOverloads = true,
  JvmStatic = true,
  JvmSynthetic = true,
  Keep = true,
  MainThread = true,
  NonRestartableComposable = true,
  NonSkippableComposable = true,
  OptIn = true,
  ReadOnlyComposable = true,
  RequiresApi = true,
  RequiresPermission = true,
  Stable = true,
  Suppress = true,
  SuppressLint = true,
  SuppressWarnings = true,
  Synchronized = true,
  TargetApi = true,
  Throws = true,
  UiThread = true,
  VisibleForTesting = true,
  WorkerThread = true,
}

local PACKAGES_WITHOUT_PREVIEWS = {
  'androidx.annotation.',
  'androidx.compose.runtime.',
  'androidx.compose.ui.UiComposable',
  'androidx.glance.',
  'java.',
  'javax.',
  'kotlin.',
  'kotlinx.',
}

local function imported_from_elsewhere(fqn)
  if not fqn or fqn:find('.preview.', 1, true) then
    return false
  end

  for _, prefix in ipairs(PACKAGES_WITHOUT_PREVIEWS) do
    if vim.startswith(fqn, prefix) then
      return true
    end
  end

  return false
end

function M.may_be_a_preview(name, fqn)
  if NEVER_PREVIEWS[name] or imported_from_elsewhere(fqn) then
    return false
  end

  return name:find('Preview', 1, true) ~= nil or not (name:match('^Experimental') or name:match('Api$'))
end

local function preview_annotations(annotations, imports)
  local found = {}
  local unknown = {}
  local slots = {}
  local composable = false

  for _, entry in ipairs(annotation_entries(annotations, imports)) do
    local expanded = multipreview.expand(entry.name)

    if entry.name == 'Preview' then
      table.insert(found, parse_arguments(entry.arguments))
      table.insert(slots, { preview = #found })
    elseif entry.name == 'Composable' then
      composable = true
    elseif expanded then
      for _, params in ipairs(expanded) do
        table.insert(found, params)
        table.insert(slots, { preview = #found })
      end
    elseif M.may_be_a_preview(entry.name, entry.fqn) then
      table.insert(unknown, entry.written)
      table.insert(slots, { unknown = true })
    end
  end

  if not composable then
    return found, {}, {}
  end

  return found, unknown, #unknown > 0 and slots or {}
end

local function imports(file)
  local by_simple_name = {}

  for _, import in ipairs(file.imports) do
    if not import.wildcard and import.fqn ~= '' then
      by_simple_name[import.alias or last_segment(import.fqn)] = import.fqn
    end
  end

  return by_simple_name
end

local function provider_reference(arguments)
  for _, argument in ipairs(arguments or {}) do
    if argument.value:match('::%s*class%s*$') then
      return (argument.value:gsub('%s*::%s*class%s*$', ''))
    end
  end
end

local function resolve_provider(reference, context)
  if not reference or reference == '' then
    return nil
  end

  if reference:find('%.') then
    return reference
  end

  local imported = context.imports[reference]
  if imported then
    return imported
  end

  if context.package then
    return context.package .. '.' .. reference
  end

  return reference
end

local function method_params(annotations, context)
  local found = {}

  for _, entry in ipairs(annotation_entries(annotations, context.imports)) do
    local provider = entry.name == 'PreviewParameter' and resolve_provider(provider_reference(entry.arguments), context)

    if provider then
      local parameter = { provider = provider }
      local arguments = parse_arguments(entry.arguments)
      if arguments.limit then
        parameter.limit = arguments.limit
      end
      table.insert(found, parameter)
    end
  end

  return found
end

local function file_class_name(filename)
  local stem = vim.fn.fnamemodify(filename, ':t:r')
  return stem:sub(1, 1):upper() .. stem:sub(2) .. 'Kt'
end

local function jvm_name(annotations)
  for _, annotation in ipairs(annotations) do
    local argument = (annotation.arguments or {})[1]
    if argument and argument.string and argument.string ~= '' and last_segment(annotation.path) == 'JvmName' then
      return argument.string
    end
  end
end

function M.inspect(source, filename)
  local file = kotlin.read(source)

  local prefix = file.package
  local class_name = jvm_name(file.file_annotations) or file_class_name(filename)
  local qualifier = prefix and (prefix .. '.' .. class_name) or class_name
  local context = { package = prefix, imports = imports(file) }

  local previews = {}
  local unresolved = {}
  local method_names = {}

  for _, declaration in ipairs(file.functions) do
    local name = declaration.name
    local method_fqn = qualifier .. '.' .. name
    local line = declaration.line
    local parameters = method_params(declaration.parameter_annotations, context)
    local found, unknown, slots = preview_annotations(declaration.annotations, context.imports)

    for _, params in ipairs(found) do
      table.insert(previews, {
        name = name,
        method_fqn = method_fqn,
        line = line,
        params = params,
        method_params = parameters,
      })
    end

    if #found > 0 or #unknown > 0 then
      table.insert(method_names, jvm_name(declaration.annotations) or name)
    end

    if #unknown > 0 then
      table.insert(unresolved, {
        name = name,
        method_fqn = method_fqn,
        line = line,
        annotations = unknown,
        slots = slots,
        method_params = parameters,
      })
    end
  end

  return {
    previews = previews,
    unresolved = unresolved,
    misparsed = file.misread,
    class_name = qualifier,
    method_names = method_names,
  }
end

function M.describe_misparsed(lines)
  if #lines == 0 then
    return nil
  end

  local where
  if #lines == 1 then
    where = ('line %d is'):format(lines[1])
  else
    where = ('lines %s and %d are'):format(table.concat(lines, ', ', 1, #lines - 1), lines[#lines])
  end

  return ('%s not read as a declaration, so previews there are missing'):format(where)
end

function M.scan(source, filename)
  return M.inspect(source, filename).previews
end

return M
