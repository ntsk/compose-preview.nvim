-- Renders sample/ end to end and fails loudly if anything about the output is
-- wrong. Unlike the unit tests this needs a JDK, the Android SDK and network
-- access, so it is a separate target: `make e2e`.
--
-- It exists to catch the one failure the unit tests structurally cannot: a
-- renderer and layoutlib pair that load fine but produce broken images.

local CASES = {
  { file = 'sample/app/src/main/java/com/example/sample/Greeting.kt', previews = 8 },
  { file = 'sample/app/src/main/java/com/example/sample/TaggedGreeting.kt', previews = 1 },
  { file = 'sample/lib/src/main/java/com/example/lib/Tag.kt', previews = 5 },
  {
    file = 'sample/app/src/main/java/com/example/sample/Multipreview.kt',
    previews = 16,
    screenshots = {
      { 'MultipreviewGreetingPreview', { name = 'Theme light' } },
      { 'MultipreviewGreetingPreview', { name = 'Theme dark', uiMode = '32' } },
      { 'MultipreviewGreetingPreview', { name = 'Light' } },
      { 'MultipreviewGreetingPreview', { name = 'Dark', uiMode = '33' } },
      { 'MultipreviewGreetingPreview', { name = 'Wide', widthDp = '480' } },
      { 'PlainGreetingPreview', { name = 'Plain' } },
      {
        'EveryAttributeGreetingPreview',
        {
          name = 'Everything',
          group = 'attributes',
          widthDp = '480',
          heightDp = '200',
          locale = 'ja',
          fontScale = '1.5',
          showBackground = 'true',
          backgroundColor = '4279312947',
          uiMode = '33',
          device = 'spec:width=411dp,height=891dp',
          wallpaper = '2',
        },
      },
      { 'RepeatedGreetingPreview', { name = 'Theme light' } },
      { 'RepeatedGreetingPreview', { name = 'Theme dark', uiMode = '32' } },
      { 'DirectAndThemedGreetingPreview', { name = 'Theme light' } },
      { 'DirectAndThemedGreetingPreview', { name = 'Theme dark', uiMode = '32' } },
      { 'DirectAndThemedGreetingPreview', { name = 'Direct' } },
      { 'ParameterGreetingPreview', { name = 'Theme light' } },
      { 'ParameterGreetingPreview', { name = 'Theme dark', uiMode = '32' } },
    },
  },
  {
    file = 'sample/app/src/main/java/com/example/sample/OptionalSlot.kt',
    previews = 6,
    unclosed_before = 'fun SlotCard(',
    screenshots = {
      { 'BeforeSlotPreview', { name = 'Before the slot' } },
      { 'SlotCardPreview', { name = 'After the slot' } },
      { 'ThemedSlotCardPreview', { name = 'Theme light' } },
      { 'ThemedSlotCardPreview', { name = 'Theme dark', uiMode = '32' } },
      { 'SlotCardTitlesPreview', { name = 'Titles' } },
    },
  },
  { file = 'sample/flavored/src/main/java/com/example/flavored/EnvironmentBadge.kt', previews = 2 },
}

local root = vim.fn.fnamemodify(vim.fn.resolve(debug.getinfo(1, 'S').source:sub(2)), ':p:h:h')
local cache = vim.fs.joinpath(root, '.tests', 'cache')

vim.opt.runtimepath:prepend(root)
vim.opt.runtimepath:prepend(vim.fs.joinpath(root, '.tests'))

local function die(message)
  io.stderr:write('e2e: ' .. message .. '\n')

  -- Whatever went wrong, the detail is in the log rather than the notification.
  -- CI throws the workspace away, so print it here or it is lost.
  local log_path = require('compose-preview').log_path()
  if vim.fn.filereadable(log_path) == 1 then
    io.stderr:write('e2e: --- ' .. log_path .. ' ---\n')
    for _, line in ipairs(vim.fn.readfile(log_path)) do
      io.stderr:write(line .. '\n')
    end
  end

  os.exit(1)
end

local work = vim.fs.joinpath(cache, 'work')

local function find_results()
  local matches = vim.fn.glob(vim.fs.joinpath(work, '*', 'results.json'), false, true)
  return matches[1]
end

-- Anything the plugin reports as an error ends the run. Matching on message
-- text instead would quietly turn a real failure into a timeout.
local failure, done
vim.notify = function(message, level)
  print(message)
  if level == vim.log.levels.ERROR then
    failure = message
  elseif message:match('rendered %d+ previews') or message:match('previews failed') then
    done = true
  end
end

local preview = require('compose-preview')
preview.setup({ cache_dir = cache, open_cmd = { 'true' } })

local function run(case)
  -- Each module renders into its own work directory. Starting from an empty
  -- one keeps a previous case's results from being mistaken for this one's.
  vim.fn.delete(work, 'rf')
  failure, done = nil, nil

  vim.cmd.edit(vim.fs.joinpath(root, case.file))

  -- The fallback to the compiled classes only runs for a file the parser gives
  -- up on, and which files those are changes with the grammar. An unclosed brace
  -- in the buffer does it for any grammar, while Gradle still compiles the file
  -- on disk.
  if case.unclosed_before then
    local lines = vim.api.nvim_buf_get_lines(0, 0, -1, false)
    local at
    for index, line in ipairs(lines) do
      if vim.startswith(line, case.unclosed_before) then
        at = index
        break
      end
    end
    if not at then
      die(('%s: no line starts with %s'):format(case.file, case.unclosed_before))
    end
    vim.api.nvim_buf_set_lines(0, at - 1, at - 1, false, { 'fun unclosed() {' })

    local source = table.concat(vim.api.nvim_buf_get_lines(0, 0, -1, false), '\n')
    if not require('compose-preview.scanner').inspect(source, case.file).incomplete then
      die(('%s: expected the scan to be incomplete after the unclosed brace'):format(case.file))
    end
  end

  preview.open()

  local finished = vim.wait(20 * 60 * 1000, function()
    return failure ~= nil or done == true
  end, 200)

  if failure then
    die(('%s: %s'):format(case.file, failure))
  end

  if not finished then
    die(('%s: timed out waiting for the render to finish'):format(case.file))
  end

  local results_path = find_results()
  if not results_path then
    die(('%s: no results.json was produced'):format(case.file))
  end

  local results = require('compose-preview.results').parse(table.concat(vim.fn.readfile(results_path), '\n'))
  if not results then
    die(('%s: results.json could not be parsed'):format(case.file))
  end

  if results.global_error then
    die(('%s: the renderer reported a global error: %s'):format(case.file, results.global_error))
  end

  local info_path = vim.fn.glob(vim.fs.joinpath(work, '*', 'gradle-info.json'), false, true)[1]
  local info = vim.json.decode(table.concat(vim.fn.readfile(info_path), '\n'))
  for _, variant in ipairs(info.availableVariants) do
    if variant:find('Test') then
      die(('%s: %s was detected as a variant'):format(case.file, variant))
    end
  end

  if case.screenshots then
    local settings_path = vim.fn.glob(vim.fs.joinpath(work, '*', 'settings.json'), false, true)[1]
    local settings = vim.json.decode(table.concat(vim.fn.readfile(settings_path), '\n'))
    local actual = vim.tbl_map(function(screenshot)
      return { screenshot.methodFQN:match('[^.]+$'), screenshot.previewParams }
    end, settings.screenshots)
    if not vim.deep_equal(actual, case.screenshots) then
      die(('%s: the previews handed to the renderer were %s'):format(case.file, vim.inspect(actual)))
    end
  end

  if #results.previews ~= case.previews then
    die(('%s: expected %d previews, got %d'):format(case.file, case.previews, #results.previews))
  end

  -- A renderer and layoutlib that disagree still exit zero, but every composable
  -- is replaced by a grey placeholder and the classes that failed to load are
  -- reported as an error alongside the image. `ok` is false in that case, which
  -- is the check that makes this whole target worth running.
  for _, item in ipairs(results.previews) do
    if not item.ok then
      local detail = item.error and item.error.message or 'unknown'
      local broken = item.error and item.error.missing_classes or {}
      if #broken > 0 then
        detail = detail .. ' (missing: ' .. table.concat(broken, ', ') .. ')'
      end
      die(('%s: %s failed: %s'):format(case.file, item.preview_id, detail))
    end

    if not item.image_path then
      die(('%s: %s produced no image'):format(case.file, item.preview_id))
    end
  end

  print(('e2e: %s: %d previews rendered cleanly'):format(case.file, #results.previews))
end

for _, case in ipairs(CASES) do
  run(case)
end
