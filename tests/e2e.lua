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
    file = 'sample/app/src/main/java/com/example/sample/RenamedFile.kt',
    previews = 3,
    screenshots = {
      { 'RenamedGreetingPreview', { name = 'Renamed' } },
      { 'RenamedThemedGreetingPreview', { name = 'Theme light' } },
      { 'RenamedThemedGreetingPreview', { name = 'Theme dark', uiMode = '32' } },
    },
  },
  {
    file = 'sample/app/src/main/java/com/example/sample/AnnotationForms.kt',
    previews = 4,
    screenshots = {
      { 'BracketedGreetingPreview', { name = 'Bracketed' } },
      { 'BracketedThemedGreetingPreview', { name = 'Theme light' } },
      { 'BracketedThemedGreetingPreview', { name = 'Theme dark', uiMode = '32' } },
      { 'AliasedGreetingPreview', { name = 'Aliased' } },
    },
  },
  { file = 'sample/flavored/src/main/java/com/example/flavored/EnvironmentBadge.kt', previews = 2 },
  {
    file = 'sample/shared/src/commonMain/kotlin/com/example/shared/SharedBadge.kt',
    previews = 3,
    screenshots = {
      { 'SharedBadgePreview', { name = 'Shared' } },
      { 'SharedBadgePreview', { name = 'Light' } },
      { 'SharedBadgePreview', { name = 'Dark', uiMode = '33' } },
    },
  },
}

local root = vim.fn.fnamemodify(vim.fn.resolve(debug.getinfo(1, 'S').source:sub(2)), ':p:h:h')
local cache = vim.fs.joinpath(root, '.tests', 'cache')

vim.opt.runtimepath:prepend(root)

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

if not vim.startswith(require('compose-preview').log_path(), vim.fs.joinpath(root, '.tests')) then
  io.stderr:write('e2e: the log would be written outside .tests; run this through `make e2e`\n')
  os.exit(1)
end

local function find_results()
  local matches = vim.fn.glob(vim.fs.joinpath(work, '*', 'results.json'), false, true)
  return matches[1]
end

-- Anything the plugin reports as an error ends the run. Matching on message
-- text instead would quietly turn a real failure into a timeout.
local failure, warning, done
vim.notify = function(message, level)
  print(message)
  if level == vim.log.levels.ERROR then
    failure = message
  elseif message:match('previews failed') then
    warning = message
    done = true
  elseif message:match('not read from the source') then
    failure = message
  elseif message:match('rendered %d+ previews') then
    done = true
  end
end

local preview = require('compose-preview')
preview.setup({ cache_dir = cache, open_cmd = { 'true' } })

local function run(case)
  -- Each module renders into its own work directory. Starting from an empty
  -- one keeps a previous case's results from being mistaken for this one's.
  vim.fn.delete(work, 'rf')
  failure, warning, done = nil, nil, nil

  vim.cmd.edit(vim.fs.joinpath(root, case.file))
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

  local inspection = require('compose-preview.scanner').inspect(
    table.concat(vim.fn.readfile(vim.fs.joinpath(root, case.file)), '\n'),
    case.file
  )
  local compiled = require('compose-preview.compiled')
  local class = compiled.read(inspection.class_name, info.projectClassPath)
  if not class then
    die(('%s: the class %s was not found to check the previews against'):format(case.file, inspection.class_name))
  end
  if not vim.deep_equal(compiled.candidates(class), vim.fn.sort(vim.deepcopy(inspection.method_names))) then
    die(
      ('%s: the compiled class has previews on %s, the source on %s'):format(
        case.file,
        vim.inspect(compiled.candidates(class)),
        vim.inspect(inspection.method_names)
      )
    )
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

  local progress_path = vim.fn.glob(vim.fs.joinpath(work, '*', 'progress.js'), false, true)[1]
  if not progress_path then
    die(('%s: no progress.js was written for the page'):format(case.file))
  end
  if not table.concat(vim.fn.readfile(progress_path), '\n'):find('BUILD SUCCESSFUL', 1, true) then
    die(('%s: the Gradle output did not reach progress.js'):format(case.file))
  end

  local page =
    table.concat(vim.fn.readfile(vim.fn.glob(vim.fs.joinpath(work, '*', 'index.html'), false, true)[1]), '\n')
  if page:find('window.__composePreviewLoading = true', 1, true) then
    die(('%s: the page was left in its loading state'):format(case.file))
  end

  if warning then
    die(('%s: the plugin reported a failure the renderer did not: %s'):format(case.file, warning))
  end

  print(('e2e: %s: %d previews rendered cleanly'):format(case.file, #results.previews))
end

local stale = vim.fs.joinpath(root, 'sample/app/build/tmp/kotlin-classes/debug/com/example/sample/GreetingKt.class')
vim.fn.mkdir(vim.fs.dirname(stale), 'p')
vim.fn.writefile({ 'left behind by a build with the Kotlin Gradle plugin' }, stale)

for _, case in ipairs(CASES) do
  run(case)
end
