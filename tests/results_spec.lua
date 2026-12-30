local results = require('compose-preview.results')

describe('results.parse', function()
  it('returns successful renders with image_path', function()
    local parsed = results.parse([[
      {
        "globalError": null,
        "screenshotResults": [
          {
            "previewId": "com.example.FooKt.Greeting_0",
            "methodFQN": "com.example.FooKt.Greeting",
            "imagePath": "/out/com/example/Greeting_0.png",
            "error": null
          }
        ]
      }
    ]])

    assert.is_nil(parsed.global_error)
    assert.are.equal(1, #parsed.previews)

    local preview = parsed.previews[1]
    assert.are.equal('com.example.FooKt.Greeting_0', preview.preview_id)
    assert.are.equal('com.example.FooKt.Greeting', preview.method_fqn)
    assert.are.equal('/out/com/example/Greeting_0.png', preview.image_path)
    assert.is_true(preview.ok)
    assert.is_nil(preview.error)
  end)

  it('normalizes errors from failed renders', function()
    local parsed = results.parse([[
      {
        "globalError": null,
        "screenshotResults": [
          {
            "previewId": "com.example.FooKt.Broken_0",
            "methodFQN": "com.example.FooKt.Broken",
            "imagePath": null,
            "error": {
              "status": "ERROR_RENDER_TASK",
              "message": "java.lang.NullPointerException",
              "stackTrace": "at com.example.FooKt.Broken(Foo.kt:12)",
              "problems": [],
              "brokenClasses": [],
              "missingClasses": ["com.example.Missing"]
            }
          }
        ]
      }
    ]])

    local preview = parsed.previews[1]
    assert.is_false(preview.ok)
    assert.is_nil(preview.image_path)
    assert.are.equal('ERROR_RENDER_TASK', preview.error.status)
    assert.are.equal('java.lang.NullPointerException', preview.error.message)
    assert.are.equal('at com.example.FooKt.Broken(Foo.kt:12)', preview.error.stack_trace)
    assert.are.same({ 'com.example.Missing' }, preview.error.missing_classes)
  end)

  it('extracts globalError', function()
    local parsed = results.parse([[
      { "globalError": "Layoutlib not found", "screenshotResults": [] }
    ]])

    assert.are.equal('Layoutlib not found', parsed.global_error)
    assert.are.same({}, parsed.previews)
  end)

  it('returns an empty list when screenshotResults is missing', function()
    local parsed = results.parse([[ { "globalError": null } ]])

    assert.are.same({}, parsed.previews)
  end)

  it('never leaks JSON null as vim.NIL', function()
    local parsed = results.parse([[
      {
        "globalError": null,
        "screenshotResults": [
          {
            "previewId": "a",
            "methodFQN": "b",
            "imagePath": null,
            "error": null
          }
        ]
      }
    ]])

    assert.are_not.equal(vim.NIL, parsed.global_error)
    assert.are_not.equal(vim.NIL, parsed.previews[1].image_path)
    assert.are_not.equal(vim.NIL, parsed.previews[1].error)
  end)

  it('keeps render problems, stripping HTML from their text', function()
    local parsed = results.parse([[
      {
        "screenshotResults": [
          {
            "previewId": "a",
            "methodFQN": "b",
            "imagePath": null,
            "error": {
              "status": "ERROR_NOT_INFLATED",
              "message": "",
              "stackTrace": "",
              "problems": [
                {
                  "html": "Exception raised during rendering: uiState is null (<A HREF=\"\">Details</A>)",
                  "stackTrace": "at Foo.kt:1"
                }
              ],
              "brokenClasses": [],
              "missingClasses": []
            }
          }
        ]
      }
    ]])

    local problems = parsed.previews[1].error.problems
    assert.are.equal(1, #problems)
    assert.are.equal('Exception raised during rendering: uiState is null', problems[1].message)
    assert.are.equal('at Foo.kt:1', problems[1].stack_trace)
  end)

  it('falls back to the first problem when message is empty', function()
    local parsed = results.parse([[
      {
        "screenshotResults": [
          {
            "previewId": "a",
            "methodFQN": "b",
            "error": {
              "status": "ERROR_NOT_INFLATED",
              "message": "",
              "problems": [{ "html": "uiState is null", "stackTrace": "" }]
            }
          }
        ]
      }
    ]])

    assert.are.equal('uiState is null', parsed.previews[1].error.message)
  end)

  it('falls back to the status when there is nothing else', function()
    local parsed = results.parse([[
      {
        "screenshotResults": [
          { "previewId": "a", "methodFQN": "b", "error": { "status": "ERROR_NOT_INFLATED", "message": "" } }
        ]
      }
    ]])

    assert.are.equal('ERROR_NOT_INFLATED', parsed.previews[1].error.message)
  end)

  it('returns nil and an error message for broken JSON', function()
    local parsed, err = results.parse('{ not json')

    assert.is_nil(parsed)
    assert.is_string(err)
  end)
end)

describe('results.parse on a render that misses classes', function()
  local function parse(error)
    local decoded = {
      screenshotResults = {
        {
          previewId = 'com.example.FooKt.Greeting_0',
          methodFQN = 'com.example.FooKt.Greeting',
          imagePath = 'com/example/FooKt/Greeting_0_0.png',
          error = error,
        },
      },
    }
    return results.parse(vim.json.encode(decoded)).previews[1]
  end

  it('says ui-tooling is missing when ComposeViewAdapter cannot be loaded', function()
    local preview = parse({
      status = 'SUCCESS',
      message = '',
      stackTrace = '',
      problems = {},
      brokenClasses = {},
      missingClasses = { 'androidx.compose.ui.tooling.ComposeViewAdapter' },
    })

    assert.is_false(preview.ok)
    assert.are.equal(results.NO_TOOLING, preview.error.message)
    assert.is_truthy(results.NO_TOOLING:find('ui-tooling', 1, true))
    assert.is_truthy(results.NO_TOOLING:find('variant', 1, true))
  end)

  it('does not use the status of a successful render as the message', function()
    local preview = parse({
      status = 'SUCCESS',
      message = '',
      stackTrace = '',
      problems = {},
      brokenClasses = {},
      missingClasses = { 'com.example.Missing' },
    })

    assert.are.equal('classes could not be loaded', preview.error.message)
  end)

  it('keeps the message the renderer gave', function()
    local preview = parse({
      status = 'ERROR_RENDER_TASK',
      message = 'java.lang.NullPointerException',
      stackTrace = '',
      problems = {},
      brokenClasses = {},
      missingClasses = { 'androidx.compose.ui.tooling.ComposeViewAdapter' },
    })

    assert.are.equal('java.lang.NullPointerException', preview.error.message)
  end)
end)

describe('results.mark_unloaded', function()
  local NOT_FOUND = {
    status = 'ERROR_INFLATION',
    message = 'GreetingKt',
    stack_trace = 'java.lang.ClassNotFoundException: GreetingKt\n\tat com.example.Loader.findClass(Loader.kt:79)',
  }

  local function failed(method, err)
    return { preview_id = method .. '_0', method_fqn = method, ok = false, error = err }
  end

  local function rendered(method, image)
    return { preview_id = method .. '_1', method_fqn = method, image_path = image, ok = true }
  end

  local function empty(path)
    return path == 'empty.png'
  end

  it('fails a preview without an image to show when its class was not found', function()
    local parsed = { previews = { failed('GreetingKt.A', NOT_FOUND), rendered('GreetingKt.B', 'empty.png') } }

    results.mark_unloaded(parsed, empty)

    assert.is_false(parsed.previews[2].ok)
    assert.are.same(NOT_FOUND, parsed.previews[2].error)
  end)

  it('recognises the class in the message of a validation error', function()
    local err = { status = 'VALIDATION_ERROR', message = "Class 'GreetingKt' could not be found on the classpath" }
    local parsed = { previews = { rendered('GreetingKt.B', 'empty.png'), failed('GreetingKt.A', err) } }

    results.mark_unloaded(parsed, empty)

    assert.is_false(parsed.previews[1].ok)
    assert.are.same(err, parsed.previews[1].error)
  end)

  it('keeps a preview that has an image to show', function()
    local parsed = { previews = { failed('GreetingKt.A', NOT_FOUND), rendered('GreetingKt.B', 'drawn.png') } }

    results.mark_unloaded(parsed, empty)

    assert.is_true(parsed.previews[2].ok)
    assert.is_nil(parsed.previews[2].error)
  end)

  it('keeps a composable that draws nothing', function()
    local parsed = { previews = { rendered('GreetingKt.A', 'empty.png'), rendered('GreetingKt.B', 'empty.png') } }

    results.mark_unloaded(parsed, empty)

    assert.is_true(parsed.previews[1].ok)
    assert.is_true(parsed.previews[2].ok)
  end)

  it('keeps it when the other preview failed for another reason', function()
    local err = { message = 'boom', stack_trace = 'java.lang.IllegalStateException: boom' }
    local parsed = { previews = { failed('GreetingKt.A', err), rendered('GreetingKt.B', 'empty.png') } }

    results.mark_unloaded(parsed, empty)

    assert.is_true(parsed.previews[2].ok)
  end)

  it('keeps it when the class that was not found is another one', function()
    local parsed = { previews = { failed('GreetingKt.A', NOT_FOUND), rendered('OtherKt.B', 'empty.png') } }

    results.mark_unloaded(parsed, empty)

    assert.is_true(parsed.previews[2].ok)
  end)

  it('does not take a class for one whose name starts the same', function()
    local parsed = { previews = { failed('Greeting.A', NOT_FOUND), rendered('Greeting.B', 'empty.png') } }

    results.mark_unloaded(parsed, empty)

    assert.is_true(parsed.previews[2].ok)
  end)
end)

describe('results.is_empty_image', function()
  local function png(width, height)
    local path = vim.fn.tempname() .. '.png'
    local file = assert(io.open(path, 'wb'))
    file:write('\137PNG\r\n\26\n', '\0\0\0\13IHDR', '\0\0\0', string.char(width), '\0\0\0', string.char(height))
    file:close()
    return path
  end

  it('is true for the 1x1 image of a render that drew nothing', function()
    assert.is_true(results.is_empty_image(png(1, 1)))
  end)

  it('is false for an image with something in it', function()
    assert.is_false(results.is_empty_image(png(200, 1)))
    assert.is_false(results.is_empty_image(png(1, 80)))
  end)

  it('is false for a file that is missing or not an image', function()
    local path = vim.fn.tempname()
    assert.is_false(results.is_empty_image(path))

    vim.fn.writefile({ 'not an image' }, path)
    assert.is_false(results.is_empty_image(path))
  end)
end)
