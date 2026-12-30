local compiled = require('compose-preview.compiled')
local discovery = require('compose-preview.discovery')
local gradle = require('compose-preview.gradle')
local html = require('compose-preview.html')
local log = require('compose-preview.log')
local progress = require('compose-preview.progress')
local renderer = require('compose-preview.renderer')
local render_results = require('compose-preview.results')
local scanner = require('compose-preview.scanner')
local settings = require('compose-preview.settings')
local toolchain = require('compose-preview.toolchain')
local view = require('compose-preview.view')

local M = {}

local OUTPUT_DIR_NAME = 'out'
local PROGRESS_INTERVAL_NS = 2e9
local PROGRESS_FLUSH_MS = 300

M.config = {
  java = nil,
  gradle_java_home = nil,
  variant = nil,
  cache_dir = nil,
  open_cmd = nil,
  timeout = renderer.DEFAULT_TIMEOUT_MS,
}

function M.setup(opts)
  M.config = vim.tbl_deep_extend('force', M.config, opts or {})
end

function M.log_path()
  return log.default_path()
end

local LEVEL_NAMES = {
  [vim.log.levels.ERROR] = 'ERROR',
  [vim.log.levels.WARN] = 'WARN',
}

local function notify(message, level)
  log.write(LEVEL_NAMES[level] or 'INFO', message)
  vim.notify('[compose-preview] ' .. message, level or vim.log.levels.INFO)
end

local function fail(message)
  notify(message .. ' (see :ComposePreviewLog)', vim.log.levels.ERROR)
end

local function write(path, content)
  vim.fn.mkdir(vim.fs.dirname(path), 'p')
  vim.fn.writefile(vim.split(content, '\n'), path)
end

local function open_in_browser(path)
  if not M.config.open_cmd then
    return vim.ui.open(path)
  end

  local cmd = vim.list_extend(vim.deepcopy(M.config.open_cmd), { path })
  vim.system(cmd, { detach = true })
end

local function progress_reporter()
  local last = 0

  return function(task)
    log.info('task ' .. task)

    local now = vim.uv.hrtime()
    if now - last > PROGRESS_INTERVAL_NS then
      last = now
      vim.notify('[compose-preview] ' .. task, vim.log.levels.INFO)
    end
  end
end

function M.source(bufnr)
  local file = vim.api.nvim_buf_get_name(bufnr)
  local lines
  if vim.bo[bufnr].modified and vim.fn.filereadable(file) == 1 then
    lines = vim.fn.readfile(file)
  else
    lines = vim.api.nvim_buf_get_lines(bufnr, 0, -1, false)
  end
  return table.concat(lines, '\n')
end

--- Resolves the buffer into everything the pipeline needs, or an error.
local function prepare(bufnr)
  local file = vim.api.nvim_buf_get_name(bufnr)
  if not file:match('%.kt$') then
    return nil, 'not a Kotlin file'
  end

  local source = M.source(bufnr)
  local inspection = scanner.inspect(source, file)
  local misparsed = scanner.describe_misparsed(inspection.misparsed)
  if #inspection.previews == 0 and #inspection.unresolved == 0 then
    local missing = discovery.describe_missing({})
    return nil, misparsed and ('%s; %s'):format(missing, misparsed) or missing
  end

  local root = gradle.find_project_root(file)
  if not root then
    return nil, 'gradlew not found'
  end

  local module = gradle.find_module(root, file)
  if not module then
    return nil, 'build.gradle not found'
  end

  local work = vim.fs.joinpath(
    M.config.cache_dir or toolchain.default_cache_dir(),
    'work',
    vim.fn.sha256(root .. module):sub(1, 16)
  )

  return {
    file = file,
    title = vim.fs.basename(file),
    inspection = inspection,
    misparsed = misparsed,
    previews = inspection.previews,
    root = root,
    module = module,
    work = work,
    output = vim.fs.joinpath(work, OUTPUT_DIR_NAME),
    metadata = vim.fs.joinpath(work, 'meta'),
    page = vim.fs.joinpath(work, 'index.html'),
    progress_path = vim.fs.joinpath(work, 'progress.js'),
    info_path = vim.fs.joinpath(work, 'gradle-info.json'),
    results_path = vim.fs.joinpath(work, 'results.json'),
    settings_path = vim.fs.joinpath(work, 'settings.json'),
    discovery_request_path = vim.fs.joinpath(work, 'discovery-request.json'),
    discovery_path = vim.fs.joinpath(work, 'discovery.json'),
  }
end

local function write_settings(job, paths, info)
  vim.fn.delete(job.output, 'rf')
  vim.fn.mkdir(job.output, 'p')
  vim.fn.mkdir(job.metadata, 'p')
  vim.fn.delete(job.results_path)

  local built, dropped = settings.build({
    previews = job.previews,
    layoutlib_path = paths.layoutlib_dir,
    output_dir = job.output,
    metadata_dir = job.metadata,
    results_path = job.results_path,
    namespace = info.namespace,
    resource_apk_path = info.resourceApkPath,
    class_path = info.classPath,
    project_class_path = info.projectClassPath,
  })

  for _, entry in ipairs(dropped) do
    log.write(
      'WARN',
      ('%s: dropped unresolvable @Preview attributes: %s'):format(
        entry.method_fqn,
        table.concat(entry.attributes, ', ')
      )
    )
  end

  write(job.settings_path, vim.json.encode(built))
end

local function write_page(job, opts)
  local token = tostring(vim.uv.hrtime())

  opts.title = job.title
  opts.token = token

  write(job.page, html.build(opts))
  write(vim.fs.joinpath(job.work, 'token.js'), html.token_script(token))
end

local function publish(job, results, output)
  render_results.mark_unloaded(results, function(image_path)
    return render_results.is_empty_image(vim.fs.joinpath(job.work, OUTPUT_DIR_NAME, image_path))
  end)

  local items = view.items(job.previews, results, OUTPUT_DIR_NAME)

  write_page(job, {
    items = items,
    global_error = results.global_error,
    generated_at = os.date('%H:%M:%S'),
    log = output,
    failures = view.failure_lines(items),
  })

  local failure = view.failure_summary(items)

  if failure then
    notify(failure, vim.log.levels.WARN)
  else
    notify(('rendered %d previews'):format(#items))
  end
end

function M.open(bufnr)
  bufnr = bufnr or vim.api.nvim_get_current_buf()

  local job, err = prepare(bufnr)
  if not job then
    return fail(err)
  end

  if vim.bo[bufnr].modified then
    notify('the buffer has unsaved changes; previews render the last saved version', vim.log.levels.WARN)
  end

  vim.fn.mkdir(job.work, 'p')
  log.info(
    ('open: file=%s root=%s module=%s previews=%d unresolved=%d'):format(
      job.file,
      job.root,
      job.module,
      #job.previews,
      #job.inspection.unresolved
    )
  )

  local java = M.config.java or renderer.find_java()
  local state = progress.new()
  if job.misparsed then
    notify(job.misparsed, vim.log.levels.WARN)
    progress.add(state, job.misparsed)
  end
  local flush_pending = false

  local function flush()
    write(job.progress_path, progress.script(state))
  end

  local function output(line)
    progress.add(state, line)

    if flush_pending then
      return
    end

    flush_pending = true
    vim.defer_fn(function()
      flush_pending = false
      flush()
    end, PROGRESS_FLUSH_MS)
  end

  local function step(message)
    notify(message)
    progress.step(state, message)
    flush()
  end

  local function show_loading()
    write_page(job, {
      items = view.loading_items(job.previews),
      loading = true,
      step = state.step,
    })
  end

  local function abort(message)
    fail(message)
    write_page(job, { items = {}, global_error = message, log = state.lines })
  end

  local function render(paths, info)
    write_settings(job, paths, info)

    step(('rendering %d previews...'):format(#job.previews))
    renderer.render({
      java = java,
      classpath = paths.classpath,
      settings_path = job.settings_path,
      results_path = job.results_path,
      timeout = M.config.timeout,
    }, function(render_err, results)
      if render_err then
        return abort(render_err)
      end
      publish(job, results, state.lines)
    end)
  end

  local function discover(paths, info)
    local missed = compiled.describe(compiled.missed(job.inspection, info.projectClassPath))
    if missed then
      notify(missed, vim.log.levels.WARN)
      progress.add(state, missed)
    end

    if #job.inspection.unresolved == 0 then
      return render(paths, info)
    end

    step('resolving preview annotations...')
    discovery.run({
      java = java,
      classpath = paths.classpath,
      request = discovery.request(info),
      request_path = job.discovery_request_path,
      output_path = job.discovery_path,
      timeout = M.config.timeout,
    }, function(discovery_err, discovered)
      if discovery_err then
        if #job.previews == 0 then
          return abort(discovery_err)
        end
        notify(discovery_err .. '; rendering only the previews read from the source', vim.log.levels.WARN)
        return render(paths, info)
      end

      local previews, unused = discovery.merge(job.inspection, discovered)
      if #previews == 0 then
        return abort(discovery.describe_missing(unused))
      end

      job.previews = previews
      show_loading()
      render(paths, info)
    end)
  end

  local function inspect(paths)
    step(('building %s...'):format(job.module == '' and ':' or job.module))

    gradle.build_and_inspect({
      root = job.root,
      module = job.module,
      variant = M.config.variant,
      info_path = job.info_path,
      java_home = M.config.gradle_java_home,
      fallback_java_home = renderer.java_home(java),
      on_progress = progress_reporter(),
      on_output = output,
    }, function(gradle_err, info)
      if gradle_err then
        return abort(gradle_err)
      end
      discover(paths, info)
    end)
  end

  step('preparing toolchain...')
  show_loading()
  open_in_browser(job.page)

  toolchain.install({ cache_dir = M.config.cache_dir }, function(install_err, paths)
    if install_err then
      return abort(install_err)
    end
    inspect(paths)
  end)
end

return M
