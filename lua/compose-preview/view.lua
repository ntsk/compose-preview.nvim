local settings = require('compose-preview.settings')

local M = {}

local MISSING = { error = { message = 'no render result' } }

local function group_by_preview_id(results)
  local grouped = {}

  for _, result in ipairs(results.previews or {}) do
    local bucket = grouped[result.preview_id] or {}
    table.insert(bucket, result)
    grouped[result.preview_id] = bucket
  end

  return grouped
end

function M.items(previews, results, output_dir_name)
  local ids = settings.preview_ids(previews)
  local grouped = group_by_preview_id(results)
  local items = {}

  for index, preview in ipairs(previews) do
    local label = (preview.params or {}).name or preview.name
    local matched = grouped[ids[index]]

    if not matched then
      matched = grouped[preview.method_fqn] or { MISSING }
      grouped[preview.method_fqn] = nil
    end

    for position, result in ipairs(matched) do
      local ok = result.ok == true and result.image_path ~= nil

      table.insert(items, {
        name = preview.name,
        label = #matched > 1 and ('%s (%d/%d)'):format(label, position, #matched) or label,
        line = preview.line,
        preview_id = ids[index],
        ok = ok,
        image_src = ok and (output_dir_name .. '/' .. result.image_path) or nil,
        error = not ok and (result.error or MISSING.error) or nil,
      })
    end
  end

  return items
end

function M.loading_items(previews)
  local items = {}

  for _, preview in ipairs(previews) do
    table.insert(items, {
      name = preview.name,
      label = (preview.params or {}).name or preview.name,
      line = preview.line,
      loading = true,
    })
  end

  return items
end

function M.failure_lines(items)
  local lines = {}

  local function add_text(text)
    for _, line in ipairs(vim.split(text, '\n')) do
      table.insert(lines, line)
    end
  end

  for _, item in ipairs(items) do
    if not item.ok and not item.loading then
      local err = item.error or {}
      local headline = err.message
      if not headline or headline == '' then
        headline = 'rendering failed'
      end

      local shown = { [headline] = true }

      local function add_once(text)
        if text and text ~= '' and not shown[text] then
          shown[text] = true
          add_text(text)
        end
      end

      table.insert(lines, '')
      add_text(('%s: %s'):format(item.label or item.name or '(unnamed)', headline))
      add_once(err.stack_trace)

      for _, problem in ipairs(err.problems or {}) do
        add_once(problem.message)
        add_once(problem.stack_trace)
      end

      if err.missing_classes and #err.missing_classes > 0 then
        table.insert(lines, 'Missing classes:')
        vim.list_extend(lines, err.missing_classes)
      end
    end
  end

  return lines
end

function M.failure_summary(items)
  local failed = vim.tbl_filter(function(item)
    return not item.ok
  end, items)

  if #failed == 0 then
    return nil
  end

  local summary = ('%d of %d previews failed'):format(#failed, #items)
  local reason = failed[1].error and failed[1].error.message

  for _, item in ipairs(failed) do
    if not reason or not item.error or item.error.message ~= reason then
      return summary
    end
  end

  return ('%s: %s'):format(summary, vim.split(reason, '\n')[1])
end

return M
