local discovery = require('compose-preview.discovery')

describe('discovery.request', function()
  it('splits the class path into directories to scan and jars to resolve against', function()
    local request = discovery.request({
      classPath = { '/work/classes', '/work/R.jar', '/m2/compose.jar' },
      projectClassPath = { '/work/classes', '/work/R.jar' },
    })

    assert.are.same({ '/work/classes' }, request.classDirectories)
    assert.are.same({ '/work/R.jar', '/m2/compose.jar' }, request.jars)
  end)

  it('encodes empty lists as JSON arrays', function()
    local encoded = vim.json.encode(discovery.request({ classPath = {}, projectClassPath = {} }))

    assert.is_truthy(encoded:find('"classDirectories":[]', 1, true))
    assert.is_truthy(encoded:find('"jars":[]', 1, true))
  end)
end)

describe('discovery.command', function()
  it('launches the finder source with the renderer on the class path', function()
    local cmd = discovery.command({
      java = '/jdk/bin/java',
      classpath = '/cache/renderer.jar:/cache/layoutlib.jar',
      source = '/plugin/java/PreviewFinder.java',
      request_path = '/work/discovery-request.json',
      output_path = '/work/discovery.json',
    })

    assert.are.same({
      '/jdk/bin/java',
      '-cp',
      '/cache/renderer.jar:/cache/layoutlib.jar',
      '/plugin/java/PreviewFinder.java',
      '/work/discovery-request.json',
      '/work/discovery.json',
    }, cmd)
  end)
end)

describe('discovery.parse', function()
  it('indexes the previews by method', function()
    local discovered = discovery.parse([[
[
  {"methodFqn": "com.example.FooKt.Greeting", "previews": [{"name": "Light"}, {"name": "Dark", "uiMode": "32"}]},
  {"methodFqn": "com.example.FooKt.Other", "previews": [{}]}
]
]])

    assert.are.same({ { name = 'Light' }, { name = 'Dark', uiMode = '32' } }, discovered['com.example.FooKt.Greeting'])
    assert.are.equal(1, #discovered['com.example.FooKt.Other'])
    assert.are.same({}, discovered['com.example.FooKt.Other'][1])
  end)

  it('returns an empty index when nothing was found', function()
    assert.are.same({}, discovery.parse('[]'))
  end)

  it('returns nil and an error when an entry has no method', function()
    local discovered, err = discovery.parse('[{"previews": [{}]}]')

    assert.is_nil(discovered)
    assert.is_string(err)
  end)

  it('returns nil and an error when the JSON is broken', function()
    local discovered, err = discovery.parse('[ broken')

    assert.is_nil(discovered)
    assert.is_string(err)
  end)
end)

describe('discovery.merge', function()
  local function source_preview(name, line, params)
    return {
      name = name,
      method_fqn = 'com.example.FooKt.' .. name,
      line = line,
      params = params or {},
      method_params = {},
    }
  end

  local function unresolved(name, line, annotations, method_params, slots)
    local entry = {
      name = name,
      method_fqn = 'com.example.FooKt.' .. name,
      line = line,
      annotations = annotations,
      method_params = method_params or {},
    }
    if slots then
      entry.slots = slots
    elseif annotations then
      entry.slots = vim.tbl_map(function()
        return { unknown = true }
      end, annotations)
    end
    return entry
  end

  it('keeps the previews of functions that needed no discovery', function()
    local inspection = { previews = { source_preview('Plain', 3, { name = 'Default' }) }, unresolved = {} }

    local previews, unused = discovery.merge(inspection, {})

    assert.are.same(inspection.previews, previews)
    assert.are.same({}, unused)
  end)

  it('expands an unresolved function into what was discovered for it', function()
    local inspection = {
      previews = {},
      unresolved = { unresolved('Themed', 7, { 'ThemePreviews' }, { { provider = 'com.example.P' } }) },
    }

    local previews = discovery.merge(inspection, {
      ['com.example.FooKt.Themed'] = { { name = 'Light' }, { name = 'Dark', uiMode = '32' } },
    })

    assert.are.same({
      {
        name = 'Themed',
        method_fqn = 'com.example.FooKt.Themed',
        line = 7,
        params = { name = 'Light' },
        method_params = { { provider = 'com.example.P' } },
      },
      {
        name = 'Themed',
        method_fqn = 'com.example.FooKt.Themed',
        line = 7,
        params = { name = 'Dark', uiMode = '32' },
        method_params = { { provider = 'com.example.P' } },
      },
    }, previews)
  end)

  it('replaces the previews read from source when the function was discovered', function()
    local inspection = {
      previews = { source_preview('Mixed', 4, { name = 'Default' }) },
      unresolved = {
        unresolved('Mixed', 4, { 'ThemePreviews' }, nil, { { preview = 1 }, { unknown = true } }),
      },
    }

    local previews = discovery.merge(inspection, {
      ['com.example.FooKt.Mixed'] = { { name = 'Default' }, { name = 'Light' }, { name = 'Dark' } },
    })

    assert.are.equal(3, #previews)
    assert.are.equal('Default', previews[1].params.name)
    assert.are.equal('Dark', previews[3].params.name)
  end)

  it('reorders discovered previews to match the source annotation order', function()
    local inspection = {
      previews = { source_preview('Mixed', 4, { name = 'Direct' }) },
      unresolved = {
        unresolved('Mixed', 4, { 'ThemePreviews' }, nil, { { unknown = true }, { preview = 1 } }),
      },
    }

    local previews = discovery.merge(inspection, {
      ['com.example.FooKt.Mixed'] = {
        { name = 'Direct' },
        { name = 'Theme light' },
        { name = 'Theme dark', uiMode = '32' },
      },
    })

    local names = vim.tbl_map(function(preview)
      return preview.params.name
    end, previews)
    assert.are.same({ 'Theme light', 'Theme dark', 'Direct' }, names)
  end)

  it('keeps a resolved preview before an unknown annotation after reordering', function()
    local inspection = {
      previews = { source_preview('Mixed', 4, { name = 'Default' }) },
      unresolved = {
        unresolved('Mixed', 4, { 'ThemePreviews' }, nil, { { preview = 1 }, { unknown = true } }),
      },
    }

    local previews = discovery.merge(inspection, {
      ['com.example.FooKt.Mixed'] = {
        { name = 'Light' },
        { name = 'Dark' },
        { name = 'Default' },
      },
    })

    local names = vim.tbl_map(function(preview)
      return preview.params.name
    end, previews)
    assert.are.same({ 'Default', 'Light', 'Dark' }, names)
  end)

  it('keeps the previews read from source when the function was not discovered', function()
    local inspection = {
      previews = { source_preview('Mixed', 4, { name = 'Default' }) },
      unresolved = { unresolved('Mixed', 4, { 'Marker' }) },
    }

    local previews, unused = discovery.merge(inspection, {})

    assert.are.same(inspection.previews, previews)
    assert.are.same({ 'Marker' }, unused)
  end)

  it('keeps functions in source order', function()
    local inspection = {
      previews = { source_preview('First', 2, { name = 'A' }), source_preview('Third', 20, { name = 'C' }) },
      unresolved = { unresolved('Second', 10, { 'ThemePreviews' }) },
    }

    local previews = discovery.merge(inspection, {
      ['com.example.FooKt.Second'] = { { name = 'B1' }, { name = 'B2' } },
    })

    local names = vim.tbl_map(function(preview)
      return preview.params.name
    end, previews)
    assert.are.same({ 'A', 'B1', 'B2', 'C' }, names)
  end)

  it('keeps the previews read from source when fewer were discovered', function()
    local inspection = {
      previews = { source_preview('Twice', 4), source_preview('Twice', 4) },
      unresolved = { unresolved('Twice', 4, { 'Marker' }) },
    }

    local previews = discovery.merge(inspection, { ['com.example.FooKt.Twice'] = { {} } })

    assert.are.equal(2, #previews)
  end)

  it('prefers what was discovered when it found as many previews as the source', function()
    local inspection = {
      previews = { source_preview('Sized', 4, { name = 'Sized' }) },
      unresolved = { unresolved('Sized', 4, { 'Marker' }) },
    }

    local previews = discovery.merge(inspection, {
      ['com.example.FooKt.Sized'] = { { name = 'Sized', widthDp = '480' } },
    })

    assert.are.same({ name = 'Sized', widthDp = '480' }, previews[1].params)
  end)

  it('leaves overloads alone, since a method name cannot tell them apart', function()
    local inspection = {
      previews = { source_preview('Card', 5, { name = 'Plain' }) },
      unresolved = { unresolved('Card', 20, { 'ThemePreviews' }, { { provider = 'com.example.P' } }) },
    }

    local previews, unused = discovery.merge(inspection, {
      ['com.example.FooKt.Card'] = { { name = 'Light' }, { name = 'Dark' } },
    })

    assert.are.same(inspection.previews, previews)
    assert.are.same({}, unused)
  end)

  it('reports each annotation that turned out not to be a preview once, sorted', function()
    local inspection = {
      previews = {},
      unresolved = { unresolved('One', 2, { 'Zeta', 'Alpha' }), unresolved('Two', 9, { 'Alpha' }) },
    }

    local previews, unused = discovery.merge(inspection, {})

    assert.are.same({}, previews)
    assert.are.same({ 'Alpha', 'Zeta' }, unused)
  end)
end)

describe('discovery.describe_missing', function()
  it('is the plain message when nothing was unknown', function()
    assert.are.equal('no @Preview found in this file', discovery.describe_missing({}))
  end)

  it('names the annotations that were not previews', function()
    local message = discovery.describe_missing({ 'Alpha', 'Zeta' })

    assert.is_truthy(message:find('no @Preview found in this file', 1, true))
    assert.is_truthy(message:find('@Alpha', 1, true))
    assert.is_truthy(message:find('@Zeta', 1, true))
  end)
end)

describe('discovery.run', function()
  local function tmpdir()
    local dir = vim.fn.tempname()
    vim.fn.mkdir(dir, 'p')
    return dir
  end

  local function fake_java(dir, script)
    local path = dir .. '/java'
    vim.fn.writefile(vim.split('#!/bin/sh\n' .. script, '\n'), path)
    vim.fn.setfperm(path, 'rwxr-xr-x')
    return path
  end

  local function run(opts)
    local done, err, discovered
    discovery.run(opts, function(run_err, result)
      done, err, discovered = true, run_err, result
    end)
    vim.wait(5000, function()
      return done
    end, 10)
    return err, discovered
  end

  local function opts(dir, java)
    return {
      java = java,
      classpath = '/cache/renderer.jar',
      source = dir .. '/PreviewFinder.java',
      request = { classDirectories = { '/work/classes' }, jars = {} },
      request_path = dir .. '/work/discovery-request.json',
      output_path = dir .. '/work/discovery.json',
    }
  end

  it('hands the request to the finder and returns what it wrote', function()
    local dir = tmpdir()
    local java =
      fake_java(dir, [[cp "$4" "$4.seen"; printf '[{"methodFqn":"a.FooKt.Bar","previews":[{"name":"Light"}]}]' > "$5"]])

    local err, discovered = run(opts(dir, java))

    assert.is_nil(err)
    assert.are.same({ { name = 'Light' } }, discovered['a.FooKt.Bar'])
    local request = vim.json.decode(table.concat(vim.fn.readfile(dir .. '/work/discovery-request.json.seen'), '\n'))
    assert.are.same({ '/work/classes' }, request.classDirectories)
  end)

  it('fails when the finder exits with an error', function()
    local dir = tmpdir()

    local err, discovered = run(opts(dir, fake_java(dir, 'exit 3')))

    assert.is_truthy(err:find('exit 3', 1, true))
    assert.is_nil(discovered)
  end)

  it('says a JDK is needed when java cannot compile the finder', function()
    local dir = tmpdir()
    local java = fake_java(
      dir,
      [[echo 'Exception in thread "main" java.lang.InternalError: Module jdk.compiler not in boot Layer' >&2; exit 1]]
    )

    local err, discovered = run(opts(dir, java))

    assert.is_truthy(err:find('JDK', 1, true))
    assert.is_truthy(err:find(java, 1, true))
    assert.is_nil(discovered)
  end)

  it('says so when the finder runs out of time', function()
    local dir = tmpdir()
    local options = opts(dir, fake_java(dir, 'exec sleep 5'))
    options.timeout = 200

    local err, discovered = run(options)

    assert.is_truthy(err:find('timed out', 1, true))
    assert.is_nil(discovered)
  end)

  it('does not accept output left behind by an earlier run', function()
    local dir = tmpdir()
    vim.fn.mkdir(dir .. '/work', 'p')
    vim.fn.writefile({ '[{"methodFqn":"a.FooKt.Stale","previews":[{}]}]' }, dir .. '/work/discovery.json')

    local err, discovered = run(opts(dir, fake_java(dir, 'exit 0')))

    assert.is_string(err)
    assert.is_nil(discovered)
  end)

  it('fails with a message instead of raising when there is no java', function()
    local dir = tmpdir()

    local err, discovered = run(opts(dir, nil))

    assert.is_truthy(err:find('Java', 1, true))
    assert.is_nil(discovered)
  end)
end)
