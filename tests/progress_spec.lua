local progress = require('compose-preview.progress')

local function decode(script)
  local json = script:match('^window%.__composePreviewProgress = (.*);$')
  assert.is_truthy(json)
  return vim.json.decode(json)
end

describe('progress.add', function()
  it('keeps the lines in order', function()
    local state = progress.new()

    progress.add(state, '> Task :app:preBuild')
    progress.add(state, '> Task :app:compileDebugKotlin')

    assert.are.same({ '> Task :app:preBuild', '> Task :app:compileDebugKotlin' }, state.lines)
  end)

  it('drops the oldest lines beyond the limit', function()
    local state = progress.new({ max_lines = 2 })

    progress.add(state, 'one')
    progress.add(state, 'two')
    progress.add(state, 'three')

    assert.are.same({ 'two', 'three' }, state.lines)
  end)
end)

describe('progress.step', function()
  it('records the step and adds it to the lines', function()
    local state = progress.new()

    progress.add(state, 'earlier output')
    progress.step(state, 'building :app...')

    assert.are.equal('building :app...', state.step)
    assert.are.same({ 'earlier output', 'building :app...' }, state.lines)
  end)
end)

describe('progress.script', function()
  it('assigns the step and the lines to a global the page reads', function()
    local state = progress.new()
    progress.step(state, 'building :app...')
    progress.add(state, '> Task :app:preBuild')

    local decoded = decode(progress.script(state))

    assert.are.equal('building :app...', decoded.step)
    assert.are.same({ 'building :app...', '> Task :app:preBuild' }, decoded.lines)
  end)

  it('emits an empty list before anything was reported', function()
    local script = progress.script(progress.new())

    assert.is_truthy(script:find('"lines":[]', 1, true))
  end)

  it('survives quotes and markup in the output', function()
    local state = progress.new()
    progress.add(state, 'e: Foo.kt: expected "</script>" here')

    local decoded = decode(progress.script(state))

    assert.are.same({ 'e: Foo.kt: expected "</script>" here' }, decoded.lines)
  end)
end)
