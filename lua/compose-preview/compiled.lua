local classfile = require('compose-preview.classfile')
local log = require('compose-preview.log')
local scanner = require('compose-preview.scanner')

local M = {}

local ADDED_BY_THE_COMPILER = {
  'org.jetbrains.annotations.',
  'org.jetbrains.kotlin.',
}

local function simple_name(fqn)
  return fqn:match('([^.$]+)$')
end

local function added_by_the_compiler(fqn)
  for _, prefix in ipairs(ADDED_BY_THE_COMPILER) do
    if vim.startswith(fqn, prefix) then
      return true
    end
  end
  return false
end

local function is_preview(fqn)
  return fqn:match('[.$]Preview$') ~= nil or fqn:match('[.$]Preview%$Container$') ~= nil
end

local function carries_a_preview(annotations)
  local composable = false
  local unknown = false

  for _, fqn in ipairs(annotations) do
    local name = simple_name(fqn)
    if is_preview(fqn) then
      return true
    elseif name == 'Composable' then
      composable = true
    elseif not added_by_the_compiler(fqn) and scanner.may_be_a_preview(name, fqn) then
      unknown = true
    end
  end

  return composable and unknown
end

local function source_name(method_name)
  return (method_name:gsub('%-[%w_]+$', ''))
end

function M.candidates(parsed)
  local seen = {}
  local names = {}

  for _, method in ipairs(parsed.methods) do
    local name = source_name(method.name)
    if not seen[name] and carries_a_preview(method.annotations) then
      seen[name] = true
      table.insert(names, name)
    end
  end

  table.sort(names)
  return names
end

function M.read(class_name, class_path)
  local relative = class_name:gsub('%.', '/') .. '.class'

  for _, directory in ipairs(class_path or {}) do
    if not directory:match('%.jar$') then
      local path = vim.fs.joinpath(directory, relative)
      local file = io.open(path, 'rb')
      if file then
        local bytes = file:read('*a')
        file:close()

        local parsed = classfile.parse(bytes)
        if not parsed then
          log.write('WARN', ('%s could not be read as a class'):format(path))
        end
        return parsed
      end
    end
  end
end

function M.missed(inspection, class_path)
  local parsed = M.read(inspection.class_name, class_path)
  if not parsed then
    return {}
  end

  local read = {}
  for _, name in ipairs(inspection.method_names) do
    read[source_name(name)] = true
  end

  return vim.tbl_filter(function(name)
    return not read[name]
  end, M.candidates(parsed))
end

function M.describe(names)
  if #names == 0 then
    return nil
  end

  if #names == 1 then
    return ('%s has a preview in the compiled class that was not read from the source'):format(names[1])
  end

  return ('%s and %s have previews in the compiled class that were not read from the source'):format(
    table.concat(names, ', ', 1, #names - 1),
    names[#names]
  )
end

return M
