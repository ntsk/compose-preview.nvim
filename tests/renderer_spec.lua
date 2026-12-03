local renderer = require('compose-preview.renderer')

describe('renderer.parse_java_version', function()
  it('reads the major number from a modern version string', function()
    assert.are.equal(21, renderer.parse_java_version('openjdk version "21.0.10" 2026-01-20'))
    assert.are.equal(17, renderer.parse_java_version('openjdk version "17.0.2" 2022-01-18'))
  end)

  it('treats the second number as major for 1.x versions', function()
    assert.are.equal(8, renderer.parse_java_version('java version "1.8.0_301"'))
  end)

  it('reads from the first line of multi-line output', function()
    local output = table.concat({
      'openjdk version "21.0.10" 2026-01-20',
      'OpenJDK Runtime Environment Corretto-21.0.10.7.1',
      'OpenJDK 64-Bit Server VM',
    }, '\n')

    assert.are.equal(21, renderer.parse_java_version(output))
  end)

  it('returns nil when it cannot parse', function()
    assert.is_nil(renderer.parse_java_version('command not found'))
  end)
end)

describe('renderer.MINIMUM_JAVA_VERSION', function()
  it('requires 21 to match what layoutlib needs', function()
    assert.are.equal(21, renderer.MINIMUM_JAVA_VERSION)
  end)
end)

describe('renderer.java_home', function()
  it('strips bin/java to get the JDK home', function()
    assert.are.equal('/jdk21/Contents/Home', renderer.java_home('/jdk21/Contents/Home/bin/java'))
  end)

  it('returns nil for a bare command name', function()
    assert.is_nil(renderer.java_home('java'))
  end)

  it('returns nil for nil', function()
    assert.is_nil(renderer.java_home(nil))
  end)
end)

describe('renderer.command', function()
  it('puts the renderer and layoutlib on -cp and calls the main class', function()
    local cmd = renderer.command({
      java = '/jdk21/bin/java',
      classpath = '/cache/renderer.jar:/cache/layoutlib.jar',
      settings_path = '/work/settings.json',
    })

    assert.are.same({
      '/jdk21/bin/java',
      '-cp',
      '/cache/renderer.jar:/cache/layoutlib.jar',
      'com.android.tools.render.common.MainKt',
      '/work/settings.json',
    }, cmd)
  end)
end)

describe('renderer.render', function()
  it('returns an error when java cannot be started', function()
    local done, received_err = false, nil
    renderer.render({
      java = '/nonexistent/java',
      classpath = '/cache/renderer.jar',
      settings_path = '/work/settings.json',
      results_path = '/work/results.json',
    }, function(err)
      done, received_err = true, err
    end)
    vim.wait(5000, function()
      return done
    end)

    assert.is_true(done)
    assert.is_string(received_err)
  end)
end)

describe('renderer.render with a java that never finishes', function()
  it('says the render timed out', function()
    local dir = vim.fn.tempname()
    vim.fn.mkdir(dir, 'p')
    local java = dir .. '/java'
    vim.fn.writefile({ '#!/bin/sh', 'exec sleep 5' }, java)
    vim.fn.setfperm(java, 'rwxr-xr-x')

    local done, received_err = false, nil
    renderer.render({
      java = java,
      classpath = '/cache/renderer.jar',
      settings_path = dir .. '/settings.json',
      results_path = dir .. '/results.json',
      timeout = 200,
    }, function(err)
      done, received_err = true, err
    end)
    vim.wait(5000, function()
      return done
    end)

    assert.is_truthy(received_err:find('timed out', 1, true))
  end)
end)

describe('renderer.java_version', function()
  local function fake_java(script)
    local dir = vim.fn.tempname()
    vim.fn.mkdir(dir, 'p')
    local path = dir .. '/java'
    vim.fn.writefile(vim.split('#!/bin/sh\n' .. script, '\n'), path)
    vim.fn.setfperm(path, 'rwxr-xr-x')
    return path
  end

  it('reads the version java reports', function()
    assert.are.equal(21, renderer.java_version(fake_java([[echo 'openjdk version "21.0.2" 2024-01-16' >&2]])))
  end)

  it('returns nil when java fails', function()
    assert.is_nil(renderer.java_version(fake_java('exit 1')))
  end)

  it('returns nil instead of raising when java cannot be started', function()
    assert.is_nil(renderer.java_version('/nonexistent/java'))
  end)
end)
