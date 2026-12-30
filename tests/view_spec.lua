local settings = require('compose-preview.settings')
local view = require('compose-preview.view')

local function preview(fqn, params, name)
  return { name = name or 'X', method_fqn = fqn, line = 1, params = params or {} }
end

describe('settings.preview_ids', function()
  it('matches the previewId order and values used in screenshots', function()
    local previews = {
      preview('com.example.FooKt.A'),
      preview('com.example.FooKt.A'),
      preview('com.example.FooKt.B'),
    }

    local ids = settings.preview_ids(previews)
    local built = settings.build({
      previews = previews,
      class_path = {},
      project_class_path = {},
    })

    assert.are.equal(3, #ids)
    for index, screenshot in ipairs(built.screenshots) do
      assert.are.equal(screenshot.previewId, ids[index])
    end
  end)
end)

describe('view.items', function()
  it('matches results by previewId and builds the relative image path', function()
    local previews = { preview('com.example.FooKt.Greeting', {}, 'Greeting') }
    local results = {
      previews = {
        {
          preview_id = 'com.example.FooKt.Greeting_0',
          image_path = 'com/example/FooKt/Greeting_0_0.png',
          ok = true,
        },
      },
    }

    local items = view.items(previews, results, 'out')

    assert.are.equal(1, #items)
    assert.is_true(items[1].ok)
    assert.are.equal('out/com/example/FooKt/Greeting_0_0.png', items[1].image_src)
  end)

  it('uses the @Preview name as the label', function()
    local previews = { preview('com.example.FooKt.Greeting', { name = 'Dark' }, 'Greeting') }
    local results = { previews = {} }

    assert.are.equal('Dark', view.items(previews, results, 'out')[1].label)
  end)

  it('falls back to the function name as the label', function()
    local previews = { preview('com.example.FooKt.Greeting', {}, 'Greeting') }
    local results = { previews = {} }

    assert.are.equal('Greeting', view.items(previews, results, 'out')[1].label)
  end)

  it('keeps each @Preview on one function as its own item', function()
    local previews = {
      preview('com.example.FooKt.G', { name = 'Light' }, 'G'),
      preview('com.example.FooKt.G', { name = 'Dark' }, 'G'),
    }
    local results = {
      previews = {
        { preview_id = 'com.example.FooKt.G_0', image_path = 'a.png', ok = true },
        { preview_id = 'com.example.FooKt.G_1', image_path = 'b.png', ok = true },
      },
    }

    local items = view.items(previews, results, 'out')

    assert.are.equal('Light', items[1].label)
    assert.are.equal('out/a.png', items[1].image_src)
    assert.are.equal('Dark', items[2].label)
    assert.are.equal('out/b.png', items[2].image_src)
  end)

  it('expands a @PreviewParameter provider into one item per rendered value', function()
    local previews = { preview('com.example.FooKt.Greeting', {}, 'Greeting') }
    local results = {
      previews = {
        { preview_id = 'com.example.FooKt.Greeting_0', image_path = 'a_0.png', ok = true },
        { preview_id = 'com.example.FooKt.Greeting_0', image_path = 'a_1.png', ok = true },
        { preview_id = 'com.example.FooKt.Greeting_0', image_path = 'a_2.png', ok = true },
      },
    }

    local items = view.items(previews, results, 'out')

    assert.are.equal(3, #items)
    assert.are.equal('out/a_0.png', items[1].image_src)
    assert.are.equal('out/a_1.png', items[2].image_src)
    assert.are.equal('out/a_2.png', items[3].image_src)
  end)

  it('numbers the labels when a preview renders several values', function()
    local previews = { preview('com.example.FooKt.G', { name = 'Dark' }, 'G') }
    local results = {
      previews = {
        { preview_id = 'com.example.FooKt.G_0', image_path = 'a.png', ok = true },
        { preview_id = 'com.example.FooKt.G_0', image_path = 'b.png', ok = true },
      },
    }

    local items = view.items(previews, results, 'out')

    assert.are.equal('Dark (1/2)', items[1].label)
    assert.are.equal('Dark (2/2)', items[2].label)
  end)

  it('leaves the label alone for a single result', function()
    local previews = { preview('com.example.FooKt.G', { name = 'Dark' }, 'G') }
    local results = {
      previews = { { preview_id = 'com.example.FooKt.G_0', image_path = 'a.png', ok = true } },
    }

    assert.are.equal('Dark', view.items(previews, results, 'out')[1].label)
  end)

  it('matches a result whose previewId is the bare method name', function()
    local previews = { preview('com.example.FooKt.Greeting', {}, 'Greeting') }
    local results = {
      previews = {
        {
          preview_id = 'com.example.FooKt.Greeting',
          image_path = 'com/example/FooKt/Greeting_0.png',
          ok = true,
        },
      },
    }

    local items = view.items(previews, results, 'out')

    assert.are.equal(1, #items)
    assert.is_true(items[1].ok)
    assert.are.equal('out/com/example/FooKt/Greeting_0.png', items[1].image_src)
  end)

  it('matches a bare previewId next to numbered ones on other functions', function()
    local previews = {
      preview('com.example.FooKt.G', { name = 'Light' }, 'G'),
      preview('com.example.FooKt.G', { name = 'Dark' }, 'G'),
      preview('com.example.FooKt.Bare', {}, 'Bare'),
    }
    local results = {
      previews = {
        { preview_id = 'com.example.FooKt.Bare', image_path = 'bare.png', ok = true },
        { preview_id = 'com.example.FooKt.G_0', image_path = 'a.png', ok = true },
        { preview_id = 'com.example.FooKt.G_1', image_path = 'b.png', ok = true },
      },
    }

    local items = view.items(previews, results, 'out')

    assert.are.equal(3, #items)
    assert.are.equal('out/a.png', items[1].image_src)
    assert.are.equal('out/b.png', items[2].image_src)
    assert.are.equal('out/bare.png', items[3].image_src)
  end)

  it('gives a bare previewId to only one preview', function()
    local previews = {
      preview('com.example.FooKt.G', {}, 'G'),
      preview('com.example.FooKt.G', {}, 'G'),
    }
    local results = {
      previews = { { preview_id = 'com.example.FooKt.G', image_path = 'a.png', ok = true } },
    }

    local items = view.items(previews, results, 'out')

    assert.are.equal(2, #items)
    assert.is_true(items[1].ok)
    assert.is_false(items[2].ok)
  end)

  it('treats a preview with no matching result as failed', function()
    local previews = { preview('com.example.FooKt.Greeting', {}, 'Greeting') }
    local items = view.items(previews, { previews = {} }, 'out')

    assert.is_false(items[1].ok)
    assert.is_string(items[1].error.message)
  end)

  it('carries the render error through unchanged', function()
    local previews = { preview('com.example.FooKt.Greeting', {}, 'Greeting') }
    local results = {
      previews = {
        {
          preview_id = 'com.example.FooKt.Greeting_0',
          ok = false,
          error = { message = 'NPE', stack_trace = 'at Foo.kt:1' },
        },
      },
    }

    local item = view.items(previews, results, 'out')[1]

    assert.is_false(item.ok)
    assert.are.equal('NPE', item.error.message)
    assert.is_nil(item.image_src)
  end)
end)

describe('view.loading_items', function()
  it('builds one loading item per preview with its label', function()
    local previews = {
      preview('com.example.FooKt.G', { name = 'Dark' }, 'G'),
      preview('com.example.FooKt.Bare', {}, 'Bare'),
    }

    local items = view.loading_items(previews)

    assert.are.equal(2, #items)
    assert.are.equal('Dark', items[1].label)
    assert.is_true(items[1].loading)
    assert.are.equal('Bare', items[2].label)
    assert.is_true(items[2].loading)
  end)
end)

describe('view.failure_lines', function()
  local function failed(label, err)
    return { name = 'X', label = label, ok = false, error = err }
  end

  it('returns nothing when every preview rendered', function()
    assert.are.same({}, view.failure_lines({ { name = 'A', label = 'A', ok = true } }))
  end)

  it('heads each failure with the label of its card', function()
    local lines = view.failure_lines({ failed('Dark', { message = 'java.lang.NullPointerException' }) })

    assert.are.same({ '', 'Dark: java.lang.NullPointerException' }, lines)
  end)

  it('adds the stack trace line by line', function()
    local lines =
      view.failure_lines({ failed('Dark', { message = 'NPE', stack_trace = 'at Foo.kt:12\n\tat Bar.kt:3' }) })

    assert.are.same({ '', 'Dark: NPE', 'at Foo.kt:12', '\tat Bar.kt:3' }, lines)
  end)

  it('adds the problems and their stack traces', function()
    local lines = view.failure_lines({
      failed('X', {
        message = 'ERROR_NOT_INFLATED',
        problems = { { message = 'uiState is null', stack_trace = 'at Oshirase.kt:12' } },
      }),
    })

    assert.are.same({ '', 'X: ERROR_NOT_INFLATED', 'uiState is null', 'at Oshirase.kt:12' }, lines)
  end)

  it('does not repeat a problem that is the message or a stack trace already shown', function()
    local lines = view.failure_lines({
      failed('X', {
        message = 'NPE',
        stack_trace = 'at Foo.kt:12',
        problems = { { message = 'NPE', stack_trace = 'at Foo.kt:12' } },
      }),
    })

    assert.are.same({ '', 'X: NPE', 'at Foo.kt:12' }, lines)
  end)

  it('lists the missing classes', function()
    local lines = view.failure_lines({
      failed('X', { message = 'classes could not be loaded', missing_classes = { 'com.example.A', 'com.example.B' } }),
    })

    assert.are.same(
      { '', 'X: classes could not be loaded', 'Missing classes:', 'com.example.A', 'com.example.B' },
      lines
    )
  end)

  it('says so when a failure carries no message', function()
    assert.are.same({ '', 'X: rendering failed' }, view.failure_lines({ failed('X', { message = '' }) }))
  end)

  it('separates the failures of several previews', function()
    local lines = view.failure_lines({ failed('A', { message = 'one' }), failed('B', { message = 'two' }) })

    assert.are.same({ '', 'A: one', '', 'B: two' }, lines)
  end)
end)

describe('view.failure_summary', function()
  local function failed(message)
    return { ok = false, error = { message = message } }
  end

  it('returns nothing when every preview rendered', function()
    assert.is_nil(view.failure_summary({ { ok = true } }))
  end)

  it('counts the failed previews', function()
    local summary = view.failure_summary({ { ok = true }, failed('boom'), failed('bang') })

    assert.are.equal('2 of 3 previews failed', summary)
  end)

  it('gives the reason when every failure has the same one', function()
    local summary = view.failure_summary({ { ok = true }, failed('no ui-tooling'), failed('no ui-tooling') })

    assert.are.equal('2 of 3 previews failed: no ui-tooling', summary)
  end)

  it('gives only the first line of the reason', function()
    local summary = view.failure_summary({ failed('java.lang.IllegalStateException\n\tat com.example.Foo') })

    assert.are.equal('1 of 1 previews failed: java.lang.IllegalStateException', summary)
  end)

  it('counts a failure without a message', function()
    assert.are.equal('1 of 1 previews failed', view.failure_summary({ { ok = false } }))
  end)
end)
