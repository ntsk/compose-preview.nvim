local multipreview = require('compose-preview.multipreview')

local M = {}

local function text(node, source)
  return vim.treesitter.get_node_text(node, source)
end

--- Iterates the direct children of `node` whose type is `kind`.
local function children(node, kind)
  return coroutine.wrap(function()
    for node_child in node:iter_children() do
      if node_child:type() == kind then
        coroutine.yield(node_child)
      end
    end
  end)
end

--- Returns the first direct child of `node` whose type is `kind`.
local function child(node, kind)
  for node_child in node:iter_children() do
    if node_child:type() == kind then
      return node_child
    end
  end
end

local function argument_value(node, source)
  if node:type() ~= 'string_literal' then
    return text(node, source)
  end

  local content = child(node, 'string_content')
  return content and text(content, source) or ''
end

local function parse_arguments(value_arguments, source)
  local params = {}
  if not value_arguments then
    return params
  end

  for argument in children(value_arguments, 'value_argument') do
    local key, value, seen_equals
    for node in argument:iter_children() do
      if node:type() == '=' then
        seen_equals = true
      elseif seen_equals then
        value = node
      else
        key = node
      end
    end
    if key and value then
      params[text(key, source)] = argument_value(value, source)
    end
  end

  return params
end

local function type_path(node, source)
  local segments = {}

  local function walk(current)
    if current:type() == 'type_identifier' then
      table.insert(segments, text(current, source))
    end
    for descendant in current:iter_children() do
      if descendant:type() ~= 'type_arguments' then
        walk(descendant)
      end
    end
  end

  walk(node)
  return table.concat(segments, '.')
end

--- Lists what one `annotation` node holds: a single annotation, or every one
--- written between the brackets of `@[A B]`.
local function annotation_entries(annotation, source, imports)
  local entries = {}

  local function add(type_node, value_arguments)
    local path = type_node and type_path(type_node, source) or ''
    if path == '' then
      return
    end

    local fqn = path:find('.', 1, true) and path or imports[path]
    table.insert(entries, {
      written = path:match('([^.]+)$'),
      name = (fqn or path):match('([^.]+)$'),
      fqn = fqn,
      value_arguments = value_arguments,
    })
  end

  for node in annotation:iter_children() do
    if node:type() == 'user_type' then
      add(node, nil)
    elseif node:type() == 'constructor_invocation' then
      add(child(node, 'user_type'), child(node, 'value_arguments'))
    end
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

local function may_be_a_preview(name, fqn)
  if NEVER_PREVIEWS[name] or imported_from_elsewhere(fqn) then
    return false
  end

  return name:find('Preview', 1, true) ~= nil or not (name:match('^Experimental') or name:match('Api$'))
end

local function preview_annotations(declaration, source, imports)
  local found = {}
  local unknown = {}
  local slots = {}
  local composable = false

  for modifiers in children(declaration, 'modifiers') do
    for annotation in children(modifiers, 'annotation') do
      for _, entry in ipairs(annotation_entries(annotation, source, imports)) do
        local expanded = multipreview.expand(entry.name)

        if entry.name == 'Preview' then
          table.insert(found, parse_arguments(entry.value_arguments, source))
          table.insert(slots, { preview = #found })
        elseif entry.name == 'Composable' then
          composable = true
        elseif expanded then
          for _, params in ipairs(expanded) do
            table.insert(found, params)
            table.insert(slots, { preview = #found })
          end
        elseif may_be_a_preview(entry.name, entry.fqn) then
          table.insert(unknown, entry.written)
          table.insert(slots, { unknown = true })
        end
      end
    end
  end

  if not composable then
    return found, {}, {}
  end

  return found, unknown, #unknown > 0 and slots or {}
end

local function function_name_node(declaration)
  local seen_fun
  for node in declaration:iter_children() do
    if node:type() == 'fun' then
      seen_fun = true
    elseif seen_fun and node:type() == 'simple_identifier' then
      return node
    end
  end
end

local function imports(root, source)
  local by_simple_name = {}

  for list in children(root, 'import_list') do
    for header in children(list, 'import_header') do
      local identifier = child(header, 'identifier')
      if identifier and not child(header, 'wildcard_import') then
        local fqn = text(identifier, source)
        local alias = child(header, 'import_alias')
        local alias_name = alias and child(alias, 'type_identifier')
        by_simple_name[alias_name and text(alias_name, source) or fqn:match('([^.]+)$')] = fqn
      end
    end
  end

  return by_simple_name
end

local function provider_reference(value_arguments, source)
  if not value_arguments then
    return nil
  end

  for argument in children(value_arguments, 'value_argument') do
    for node in argument:iter_children() do
      local kind = node:type()
      if kind == 'callable_reference' or kind == 'navigation_expression' then
        local reference = text(node, source)
        if reference:match('::%s*class%s*$') then
          return (reference:gsub('%s*::%s*class%s*$', ''))
        end
      end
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

local function preview_parameters(annotation, source, context)
  local found = {}

  for _, entry in ipairs(annotation_entries(annotation, source, context.imports)) do
    local provider = entry.name == 'PreviewParameter'
      and resolve_provider(provider_reference(entry.value_arguments, source), context)

    if provider then
      local parameter = { provider = provider }
      local arguments = parse_arguments(entry.value_arguments, source)
      if arguments.limit then
        parameter.limit = arguments.limit
      end
      table.insert(found, parameter)
    end
  end

  return found
end

local function method_params(declaration, source, context)
  local found = {}

  for parameters in children(declaration, 'function_value_parameters') do
    for modifiers in children(parameters, 'parameter_modifiers') do
      for annotation in children(modifiers, 'annotation') do
        vim.list_extend(found, preview_parameters(annotation, source, context))
      end
    end
  end

  return found
end

local function package_name(root, source)
  local header = child(root, 'package_header')
  local identifier = header and child(header, 'identifier')
  return identifier and text(identifier, source) or nil
end

local function file_class_name(filename)
  local stem = vim.fn.fnamemodify(filename, ':t:r')
  return stem:sub(1, 1):upper() .. stem:sub(2) .. 'Kt'
end

local function jvm_name(root, source)
  for annotation in children(root, 'file_annotation') do
    for invocation in children(annotation, 'constructor_invocation') do
      local type_node = child(invocation, 'user_type')
      local arguments = child(invocation, 'value_arguments')
      local argument = arguments and child(arguments, 'value_argument')
      local literal = argument and child(argument, 'string_literal')

      if literal and type_node and type_path(type_node, source):match('[^.]+$') == 'JvmName' then
        local name = argument_value(literal, source)
        if name ~= '' then
          return name
        end
      end
    end
  end
end

function M.inspect(source, filename, language)
  language = language or 'kotlin'

  local ok, parser = pcall(vim.treesitter.get_string_parser, source, language)
  if not ok then
    return nil, ('the %s treesitter parser is not available'):format(language)
  end

  local root = parser:parse()[1]:root()

  local prefix = package_name(root, source)
  local class_name = jvm_name(root, source) or file_class_name(filename)
  local qualifier = prefix and (prefix .. '.' .. class_name) or class_name
  local context = { package = prefix, imports = imports(root, source) }

  local previews = {}
  local unresolved = {}

  for declaration in children(root, 'function_declaration') do
    local name_node = function_name_node(declaration)
    if name_node then
      local name = text(name_node, source)
      local method_fqn = qualifier .. '.' .. name
      local line = name_node:start() + 1
      local parameters = method_params(declaration, source, context)
      local found, unknown, slots = preview_annotations(declaration, source, context.imports)

      for _, params in ipairs(found) do
        table.insert(previews, {
          name = name,
          method_fqn = method_fqn,
          line = line,
          params = params,
          method_params = parameters,
        })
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
  end

  local misparsed = {}
  local annotated_from
  for node in root:iter_children() do
    local line = node:start() + 1
    local first = node:child(0)
    if node:type() == 'annotation' then
      annotated_from = annotated_from or line
    elseif node:type() == 'prefix_expression' and first and first:type() == 'annotation' then
      table.insert(misparsed, annotated_from or line)
      annotated_from = nil
    elseif annotated_from then
      table.insert(misparsed, annotated_from)
      annotated_from = nil
    end
  end
  if annotated_from then
    table.insert(misparsed, annotated_from)
  end

  return { previews = previews, unresolved = unresolved, misparsed = misparsed }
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

  return ('%s not read as a declaration, so previews there are missing; '):format(where)
    .. 'if a declaration starts there, the kotlin parser is outdated (see :checkhealth compose-preview)'
end

function M.scan(source, filename, language)
  local inspection, err = M.inspect(source, filename, language)
  if not inspection then
    return nil, err
  end

  return inspection.previews
end

return M
