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

  it('returns the @PreviewParameter providers of each method next to the previews', function()
    local discovered, method_params = discovery.parse([[
[
  {
    "methodFqn": "com.example.FooKt.Greeting",
    "previews": [{}],
    "parameters": [{"provider": "com.example.NameProvider", "limit": "2"}]
  },
  {"methodFqn": "com.example.FooKt.Other", "previews": [{}], "parameters": []},
  {"methodFqn": "com.example.FooKt.Plain", "previews": [{}]}
]
]])

    assert.are.equal(1, #discovered['com.example.FooKt.Greeting'])
    assert.are.same({
      ['com.example.FooKt.Greeting'] = { { provider = 'com.example.NameProvider', limit = '2' } },
    }, method_params)
  end)

  it('leaves out parameters that name no provider', function()
    local _, method_params = discovery.parse(
      '[{"methodFqn": "a.FooKt.Bar", "previews": [{}], "parameters": [{"limit": "2"}, {"provider": "a.P"}]}]'
    )

    assert.are.same({ ['a.FooKt.Bar'] = { { provider = 'a.P' } } }, method_params)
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

describe('discovery.needed', function()
  it('is not needed when the scan read everything', function()
    assert.is_false(discovery.needed({ previews = { {} }, unresolved = {}, incomplete = false }))
  end)

  it('is needed for an annotation the scanner does not know', function()
    assert.is_true(discovery.needed({ previews = {}, unresolved = { {} }, incomplete = false }))
  end)

  it('is needed when the file could not be parsed completely', function()
    assert.is_true(discovery.needed({ previews = { {} }, unresolved = {}, incomplete = true }))
  end)
end)

describe('discovery.merge for an incomplete scan', function()
  local function source_preview(name, line, params)
    return {
      name = name,
      method_fqn = 'com.example.FooKt.' .. name,
      line = line,
      params = params or {},
      method_params = {},
    }
  end

  local function inspection(fields)
    return vim.tbl_extend('force', {
      previews = {},
      unresolved = {},
      incomplete = true,
      class_fqn = 'com.example.FooKt',
      declared = {},
    }, fields or {})
  end

  it('adds the previews of functions the scanner could not see', function()
    local previews = discovery.merge(inspection({ declared = { ButtonPreview = 16 } }), {
      ['com.example.FooKt.ButtonPreview'] = { { name = 'Light' }, { name = 'Dark', uiMode = '32' } },
    })

    assert.are.same({
      {
        name = 'ButtonPreview',
        method_fqn = 'com.example.FooKt.ButtonPreview',
        line = 16,
        params = { name = 'Light' },
        method_params = {},
      },
      {
        name = 'ButtonPreview',
        method_fqn = 'com.example.FooKt.ButtonPreview',
        line = 16,
        params = { name = 'Dark', uiMode = '32' },
        method_params = {},
      },
    }, previews)
  end)

  it('takes their @PreviewParameter providers from the compiled classes', function()
    local previews = discovery.merge(
      inspection({ declared = { NamesPreview = 30 } }),
      { ['com.example.FooKt.NamesPreview'] = { {} } },
      { ['com.example.FooKt.NamesPreview'] = { { provider = 'com.example.NameProvider' } } }
    )

    assert.are.same({ { provider = 'com.example.NameProvider' } }, previews[1].method_params)
  end)

  it('leaves the previews of other files alone', function()
    local previews = discovery.merge(inspection(), {
      ['com.example.BarKt.Elsewhere'] = { {} },
      ['com.example.FooKtx.Lookalike'] = { {} },
      ['com.example.FooKt.Companion.Nested'] = { {} },
    })

    assert.are.same({}, previews)
  end)

  it('does not repeat a function the scanner did see', function()
    local seen = source_preview('BeforePreview', 5, { name = 'Before' })

    local previews = discovery.merge(inspection({ previews = { seen }, declared = { BeforePreview = 5 } }), {
      ['com.example.FooKt.BeforePreview'] = { { name = 'Before' } },
    })

    assert.are.same({ seen }, previews)
  end)

  it('puts them in source order among the functions the scanner saw', function()
    local previews = discovery.merge(
      inspection({
        previews = { source_preview('Second', 10, { name = 'B' }) },
        declared = { First = 2, Second = 10, Third = 20 },
      }),
      {
        ['com.example.FooKt.Third'] = { { name = 'C' } },
        ['com.example.FooKt.First'] = { { name = 'A' } },
      }
    )

    local names = vim.tbl_map(function(preview)
      return preview.params.name
    end, previews)
    assert.are.same({ 'A', 'B', 'C' }, names)
  end)

  it('puts functions whose line is unknown last, by name', function()
    local previews = discovery.merge(
      inspection({ previews = { source_preview('Seen', 10, { name = 'Seen' }) } }),
      {
        ['com.example.FooKt.Zeta'] = { { name = 'Z' } },
        ['com.example.FooKt.Alpha'] = { { name = 'A' } },
      }
    )

    local names = vim.tbl_map(function(preview)
      return preview.params.name
    end, previews)
    assert.are.same({ 'Seen', 'A', 'Z' }, names)
    assert.is_nil(previews[2].line)
  end)

  it('adds nothing when the scan was complete', function()
    local previews = discovery.merge(inspection({ incomplete = false }), {
      ['com.example.FooKt.ButtonPreview'] = { {} },
    })

    assert.are.same({}, previews)
  end)

  it('matches a file without a package', function()
    local previews = discovery.merge(inspection({ class_fqn = 'FooKt' }), {
      ['FooKt.ButtonPreview'] = { {} },
      ['com.example.FooKt.Other'] = { {} },
    })

    assert.are.equal(1, #previews)
    assert.are.equal('FooKt.ButtonPreview', previews[1].method_fqn)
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
  it('says so when the file could not be parsed completely', function()
    local message = discovery.describe_missing({}, true)

    assert.is_truthy(message:find('no @Preview found in this file', 1, true))
    assert.is_truthy(message:find('could not be parsed completely', 1, true))
  end)

  it('names the annotations as well when the file could not be parsed completely', function()
    local message = discovery.describe_missing({ 'Alpha' }, true)

    assert.is_truthy(message:find('@Alpha', 1, true))
    assert.is_truthy(message:find('could not be parsed completely', 1, true))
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

  it('returns the @PreviewParameter providers the finder wrote', function()
    local dir = tmpdir()
    local java = fake_java(
      dir,
      [[printf '[{"methodFqn":"a.FooKt.Bar","previews":[{}],"parameters":[{"provider":"a.P"}]}]' > "$5"]]
    )

    local done, method_params
    discovery.run(opts(dir, java), function(_, _, result)
      done, method_params = true, result
    end)
    vim.wait(5000, function()
      return done
    end, 10)

    assert.are.same({ ['a.FooKt.Bar'] = { { provider = 'a.P' } } }, method_params)
  end)

  it('fails when the finder exits with an error', function()
    local dir = tmpdir()

    local err, discovered = run(opts(dir, fake_java(dir, 'exit 3')))

    assert.is_truthy(err:find('exit 3', 1, true))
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
