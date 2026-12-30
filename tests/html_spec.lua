local html = require('compose-preview.html')

describe('html.escape', function()
  it('turns HTML special characters into entities', function()
    assert.are.equal('&lt;script&gt;', html.escape('<script>'))
    assert.are.equal('a &amp; b', html.escape('a & b'))
    assert.are.equal('&quot;x&quot;', html.escape('"x"'))
  end)

  it('does not double-escape ampersands', function()
    assert.are.equal('&lt;a&gt; &amp; &lt;b&gt;', html.escape('<a> & <b>'))
  end)
end)

describe('html.build', function()
  local function build(items, opts)
    opts = opts or {}
    opts.title = opts.title or 'Greeting.kt'
    opts.items = items
    return html.build(opts)
  end

  it('shows the title in the heading', function()
    local page = build({})

    assert.is_truthy(page:find('Greeting.kt', 1, true))
  end)

  it('lays out successful previews as img elements', function()
    local page = build({
      { name = 'GreetingPreview', ok = true, image_src = 'out/com/example/GreetingPreview_0_0.png' },
    })

    assert.is_truthy(page:find('src="out/com/example/GreetingPreview_0_0.png"', 1, true))
    assert.is_truthy(page:find('GreetingPreview', 1, true))
  end)

  it('marks a failed preview on its card and leaves the details to the log', function()
    local page = build({
      {
        name = 'BrokenPreview',
        ok = false,
        error = { message = 'java.lang.NullPointerException', stack_trace = 'at Foo.kt:12' },
      },
    })

    assert.is_truthy(page:find('class="card failed"', 1, true))
    assert.is_truthy(page:find('BrokenPreview', 1, true))
    assert.is_nil(page:find('java.lang.NullPointerException', 1, true))
    assert.is_nil(page:find('at Foo.kt:12', 1, true))
    assert.is_nil(page:find('<img', 1, true))
  end)

  it('escapes HTML in preview names', function()
    local page = build({
      { name = '<script>alert(1)</script>', ok = true, image_src = 'a.png' },
    })

    assert.is_nil(page:find('<script>alert(1)</script>', 1, true))
    assert.is_truthy(page:find('&lt;script&gt;', 1, true))
  end)

  it('escapes HTML in the log', function()
    local page = build({}, { log = { 'X: <img src=x onerror=alert(1)>' } })

    assert.is_nil(page:find('<img src=x', 1, true))
    assert.is_truthy(page:find('&lt;img src=x', 1, true))
  end)

  it('says so when there are no previews', function()
    local page = build({})

    assert.is_truthy(page:find('@Preview', 1, true))
  end)

  it('surfaces a global error prominently', function()
    local page = build({}, { global_error = 'Layoutlib not found' })

    assert.is_truthy(page:find('Layoutlib not found', 1, true))
  end)

  it('prefers the label over the preview name', function()
    local page = build({
      { name = 'GreetingSizePreview', label = 'Wide', ok = true, image_src = 'a.png' },
    })

    assert.is_truthy(page:find('Wide', 1, true))
  end)

  it('embeds a token for auto reload', function()
    local page = build({}, { token = 'abc123' })

    assert.is_truthy(page:find('abc123', 1, true))
  end)

  it('shows a loading card without an image or an error', function()
    local page = build({ { name = 'GreetingPreview', label = 'Light', loading = true } })

    assert.is_truthy(page:find('class="card loading"', 1, true))
    assert.is_truthy(page:find('Light', 1, true))
    assert.is_falsy(page:find('<img', 1, true))
    assert.is_falsy(page:find('rendering failed', 1, true))
  end)

  it('does not mark a finished page as loading', function()
    local page = build({ { name = 'GreetingPreview', ok = true, image_src = 'a.png' } }, { token = 'abc123' })

    assert.is_falsy(page:find('window.__composePreviewLoading = true', 1, true))
    assert.is_falsy(page:find('id="log"', 1, true))
  end)

  it('marks a loading page and gives it a step and a log to fill', function()
    local page = build({}, { loading = true, step = 'building :app...', token = 'abc123' })

    assert.is_truthy(page:find('window.__composePreviewLoading = true', 1, true))
    assert.is_truthy(page:find('id="step"', 1, true))
    assert.is_truthy(page:find('building :app...', 1, true))
    assert.is_truthy(page:find('id="log"', 1, true))
  end)

  it('does not say there are no previews while loading', function()
    local page = build({}, { loading = true })

    assert.is_falsy(page:find('No @Preview to show', 1, true))
  end)

  it('shows the log of a failed run', function()
    local page = build({}, {
      global_error = 'Gradle failed (exit 1): Compilation error',
      log = { '> Task :app:compileDebugKotlin FAILED', 'e: Foo.kt:3 <T> is not allowed' },
    })

    assert.is_truthy(page:find('Gradle failed (exit 1): Compilation error', 1, true))
    assert.is_truthy(page:find('&gt; Task :app:compileDebugKotlin FAILED', 1, true))
    assert.is_truthy(page:find('&lt;T&gt; is not allowed', 1, true))
  end)

  it('does not say there are no previews when the run failed', function()
    local page = build({}, { global_error = 'Gradle failed', log = {} })

    assert.is_falsy(page:find('No @Preview to show', 1, true))
  end)

  it('does not count the previews of a run that failed before rendering', function()
    local page = build({}, { global_error = 'Gradle failed', log = {} })

    assert.is_falsy(page:find('0 previews', 1, true))
  end)

  it('opens the log while loading', function()
    local page = build({}, { loading = true })

    assert.is_truthy(page:find('<details class="log" open>', 1, true))
  end)

  it('opens the log of a run that failed', function()
    local page = build({}, { global_error = 'Gradle failed', log = { 'BUILD FAILED' } })

    assert.is_truthy(page:find('<details class="log" open>', 1, true))
  end)

  it('opens the log when a preview failed', function()
    local page = build({
      { name = 'A', ok = true, image_src = 'a.png' },
      { name = 'B', ok = false, error = { message = 'NPE' } },
    }, { log = { 'BUILD SUCCESSFUL' } })

    assert.is_truthy(page:find('<details class="log" open>', 1, true))
  end)

  it('puts the failures of the previews after the output, where the page can scroll to them', function()
    local page = build({ { name = 'B', ok = false, error = { message = 'NPE' } } }, {
      log = { 'BUILD SUCCESSFUL' },
      failures = { '', 'B: <NPE>', 'at Foo.kt:12' },
    })

    assert.is_truthy(page:find('BUILD SUCCESSFUL\n<span id="failures">\nB: &lt;NPE&gt;\nat Foo.kt:12</span>', 1, true))
  end)

  it('has nothing to scroll to when no preview failed', function()
    local page = build(
      { { name = 'A', ok = true, image_src = 'a.png' } },
      { log = { 'BUILD SUCCESSFUL' }, failures = {} }
    )

    assert.is_nil(page:find('id="failures"', 1, true))
  end)

  it('puts a button next to the log to copy it', function()
    local page = build({}, { log = { 'BUILD SUCCESSFUL' } })

    assert.is_truthy(page:find('<button type="button" id="copy-log"', 1, true))
  end)

  it('shows the copy button as an icon with a name for screen readers', function()
    local page = build({}, { log = { 'BUILD SUCCESSFUL' } })
    local button = page:match('<button type="button" id="copy%-log".-</button>')

    assert.is_truthy(button:find('aria-label="Copy the build log"', 1, true))
    assert.is_truthy(button:find('<svg', 1, true))
    assert.is_nil(button:find('>Copy<', 1, true))
  end)

  it('has no copy button without a log', function()
    local page = build({ { name = 'A', ok = true, image_src = 'a.png' } })

    assert.is_nil(page:find('<button type="button" id="copy-log"', 1, true))
  end)

  it('keeps the log folded away when every preview rendered', function()
    local page = build({ { name = 'A', ok = true, image_src = 'a.png' } }, { log = { 'BUILD SUCCESSFUL in 3s' } })

    assert.is_truthy(page:find('<details class="log">', 1, true))
    assert.is_truthy(page:find('BUILD SUCCESSFUL in 3s', 1, true))
  end)
end)
