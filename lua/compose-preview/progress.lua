local M = {}

M.MAX_LINES = 200

function M.new(opts)
  return {
    step = nil,
    lines = {},
    max_lines = (opts or {}).max_lines or M.MAX_LINES,
  }
end

function M.add(state, line)
  table.insert(state.lines, line)

  while #state.lines > state.max_lines do
    table.remove(state.lines, 1)
  end
end

function M.step(state, message)
  state.step = message
  M.add(state, message)
end

function M.script(state)
  local step = state.step and vim.json.encode(state.step) or 'null'
  local lines = table.concat(vim.tbl_map(vim.json.encode, state.lines), ',')

  return ('window.__composePreviewProgress = {"step":%s,"lines":[%s]};'):format(step, lines)
end

return M
