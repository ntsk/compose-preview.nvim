local log = require('compose-preview.log')
local renderer = require('compose-preview.renderer')

local M = {}

function M.source()
  return vim.api.nvim_get_runtime_file('java/PreviewFinder.java', false)[1]
end

local function is_jar(path)
  return path:match('%.jar$') ~= nil
end

function M.request(info)
  return {
    classDirectories = vim.tbl_filter(function(path)
      return not is_jar(path)
    end, info.projectClassPath or {}),
    jars = vim.tbl_filter(is_jar, info.classPath or {}),
  }
end

function M.command(opts)
  return { opts.java, '-cp', opts.classpath, opts.source, opts.request_path, opts.output_path }
end

function M.parse(raw)
  local ok, decoded = pcall(vim.json.decode, raw, { luanil = { object = true, array = true } })
  if not ok or type(decoded) ~= 'table' then
    return nil, 'the discovered previews could not be parsed'
  end

  local discovered = {}
  for _, method in ipairs(decoded) do
    if type(method) ~= 'table' or type(method.methodFqn) ~= 'string' then
      return nil, 'the discovered previews could not be parsed'
    end
    discovered[method.methodFqn] = method.previews or {}
  end

  return discovered
end

local function params_equal(a, b)
  if vim.tbl_count(a) ~= vim.tbl_count(b) then
    return false
  end

  for key, value in pairs(a) do
    if b[key] ~= value then
      return false
    end
  end

  return true
end

--- Puts discovered previews into source annotation order: each preview that
--- equals one read from the source keeps that slot, and the rest fill the
--- unknown-annotation slots as a single block at the first of them.
local function reorder(source_previews, slots, discovered_params)
  if not slots or #slots == 0 or #source_previews == 0 then
    return discovered_params
  end

  local used = {}
  local matched = {}

  for slot_index, slot in ipairs(slots) do
    if slot.preview then
      local want = source_previews[slot.preview].params
      for index, params in ipairs(discovered_params) do
        if not used[index] and params_equal(want, params) then
          used[index] = true
          matched[slot_index] = params
          break
        end
      end
    end
  end

  local remaining = {}
  for index, params in ipairs(discovered_params) do
    if not used[index] then
      table.insert(remaining, params)
    end
  end

  local ordered = {}
  local remaining_emitted = false
  for slot_index, slot in ipairs(slots) do
    if slot.preview then
      if matched[slot_index] then
        table.insert(ordered, matched[slot_index])
      end
    elseif not remaining_emitted then
      vim.list_extend(ordered, remaining)
      remaining_emitted = true
    end
  end

  if not remaining_emitted then
    vim.list_extend(ordered, remaining)
  end

  return ordered
end

function M.merge(inspection, discovered)
  local functions = {}
  local by_declaration = {}
  local declarations = {}

  local function entry(method_fqn, line)
    local key = method_fqn .. '#' .. line
    local existing = by_declaration[key]
    if not existing then
      existing = { method_fqn = method_fqn, line = line, order = #functions + 1, previews = {} }
      by_declaration[key] = existing
      table.insert(functions, existing)
      declarations[method_fqn] = (declarations[method_fqn] or 0) + 1
    end
    return existing
  end

  for _, preview in ipairs(inspection.previews) do
    table.insert(entry(preview.method_fqn, preview.line).previews, preview)
  end
  for _, unresolved in ipairs(inspection.unresolved) do
    entry(unresolved.method_fqn, unresolved.line).unresolved = unresolved
  end

  table.sort(functions, function(a, b)
    if a.line ~= b.line then
      return a.line < b.line
    end
    return a.order < b.order
  end)

  local previews = {}
  local unused = {}

  for _, fn in ipairs(functions) do
    local identifiable = fn.unresolved and declarations[fn.method_fqn] == 1
    local found = identifiable and discovered[fn.method_fqn] or {}

    if #found > 0 and #found >= #fn.previews then
      local ordered = reorder(fn.previews, fn.unresolved.slots, found)
      for _, params in ipairs(ordered) do
        table.insert(previews, {
          name = fn.unresolved.name,
          method_fqn = fn.method_fqn,
          line = fn.line,
          params = params,
          method_params = fn.unresolved.method_params,
        })
      end
    else
      vim.list_extend(previews, fn.previews)
      if identifiable and #found == 0 then
        for _, annotation in ipairs(fn.unresolved.annotations) do
          unused[annotation] = true
        end
      end
    end
  end

  local names = vim.tbl_keys(unused)
  table.sort(names)

  return previews, names
end

function M.describe_missing(annotations)
  if #annotations == 0 then
    return 'no @Preview found in this file'
  end

  local names = vim.tbl_map(function(name)
    return '@' .. name
  end, annotations)

  return ('no @Preview found in this file (%s did not resolve to a preview)'):format(table.concat(names, ', '))
end

local function describe_failure(java, result, detail)
  if detail:find('jdk.compiler', 1, true) then
    return ('preview discovery needs a JDK, and %s has no compiler'):format(java)
  end
  if result.code == renderer.TIMEOUT_EXIT_CODE then
    return 'preview discovery timed out'
  end
  return ('preview discovery failed (exit %d)'):format(result.code)
end

function M.run(opts, on_done)
  if not opts.java then
    return vim.schedule(function()
      on_done(
        ('Java %d or newer not found. set opts.java to an absolute path to java'):format(renderer.MINIMUM_JAVA_VERSION)
      )
    end)
  end

  local source = opts.source or M.source()
  if not source then
    return vim.schedule(function()
      on_done('PreviewFinder.java not found')
    end)
  end

  vim.fn.mkdir(vim.fs.dirname(opts.request_path), 'p')
  vim.fn.writefile({ vim.json.encode(opts.request) }, opts.request_path)
  vim.fn.delete(opts.output_path)

  local cmd = M.command({
    java = opts.java,
    classpath = opts.classpath,
    source = source,
    request_path = opts.request_path,
    output_path = opts.output_path,
  })
  log.info('running: ' .. table.concat(cmd, ' '))

  local spawned, spawn_err = pcall(vim.system, cmd, {
    text = true,
    timeout = opts.timeout or renderer.DEFAULT_TIMEOUT_MS,
  }, function(result)
    vim.schedule(function()
      if result.code ~= 0 or vim.fn.filereadable(opts.output_path) ~= 1 then
        local detail = vim.trim((result.stderr or '') .. (result.stdout or ''))
        log.error(('preview discovery exited %d\n%s'):format(result.code, detail))
        return on_done(describe_failure(opts.java, result, detail))
      end

      local discovered, err = M.parse(table.concat(vim.fn.readfile(opts.output_path), '\n'))
      on_done(err, discovered)
    end)
  end)

  if not spawned then
    vim.schedule(function()
      on_done(('failed to start %s: %s'):format(opts.java, tostring(spawn_err)))
    end)
  end
end

return M
