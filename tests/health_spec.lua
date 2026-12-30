local health = require('compose-preview.health')

local function env(overrides)
  return vim.tbl_extend('force', {
    nvim_supported = true,
    windows = false,
    java = '/jdk21/bin/java',
    java_version = 21,
    java_compiler = true,
    kotlin_parser = true,
    kotlin_parser_losses = {},
    executables = { curl = true, unzip = true },
    toolchain_installed = true,
    cache_dir = '/cache',
  }, overrides or {})
end

local function by_name(results)
  local map = {}
  for _, result in ipairs(results) do
    map[result.name] = result
  end
  return map
end

describe('health.evaluate', function()
  it('reports every check with a name and a status', function()
    for _, result in ipairs(health.evaluate(env())) do
      assert.is_string(result.name)
      assert.is_truthy(result.status == 'ok' or result.status == 'warn' or result.status == 'error')
      assert.is_string(result.message)
    end
  end)

  it('is all ok on a healthy setup', function()
    for _, result in ipairs(health.evaluate(env())) do
      assert.are.equal('ok', result.status)
    end
  end)

  it('errors when java is missing', function()
    local without_java = env()
    without_java.java, without_java.java_version = nil, nil

    local result = by_name(health.evaluate(without_java)).java

    assert.are.equal('error', result.status)
    assert.is_string(result.advice)
  end)

  it('errors when java is too old and names the version found', function()
    local result = by_name(health.evaluate(env({ java_version = 17 }))).java

    assert.are.equal('error', result.status)
    assert.is_truthy(result.message:find('17', 1, true))
    assert.is_truthy(result.message:find('21', 1, true))
  end)

  it('warns when java comes without a compiler', function()
    local result = by_name(health.evaluate(env({ java_compiler = false }))).java

    assert.are.equal('warn', result.status)
    assert.is_truthy(result.message:find('multipreview', 1, true))
    assert.is_truthy(result.advice:find('JDK', 1, true))
  end)

  it('does not warn when it could not tell whether java has a compiler', function()
    local unknown = env()
    unknown.java_compiler = nil

    assert.are.equal('ok', by_name(health.evaluate(unknown)).java.status)
  end)

  it('errors when the kotlin parser is missing', function()
    local result = by_name(health.evaluate(env({ kotlin_parser = false })))['treesitter']

    assert.are.equal('error', result.status)
    assert.is_string(result.advice)
  end)

  it('warns when the kotlin parser is outdated, naming what it loses', function()
    local losses = { 'the first kind of function', 'the second kind of function' }
    local result = by_name(health.evaluate(env({ kotlin_parser_losses = losses })))['treesitter']

    assert.are.equal('warn', result.status)
    assert.is_truthy(result.message:find('the first kind of function', 1, true))
    assert.is_truthy(result.message:find('the second kind of function', 1, true))
    assert.is_truthy(result.advice:find('update', 1, true))
  end)

  it('does not call a missing kotlin parser outdated', function()
    local result =
      by_name(health.evaluate(env({ kotlin_parser = false, kotlin_parser_losses = { 'a function' } })))['treesitter']

    assert.are.equal('error', result.status)
  end)

  it('errors when a required executable is missing', function()
    local result = by_name(health.evaluate(env({ executables = { curl = false, unzip = true } }))).curl

    assert.are.equal('error', result.status)
  end)

  it('reports Windows as unsupported', function()
    local result = by_name(health.evaluate(env({ windows = true }))).os

    assert.are.equal('error', result.status)
    assert.is_string(result.advice)
  end)

  it('reports an unsupported Neovim version as an error', function()
    local result = by_name(health.evaluate(env({ nvim_supported = false })))['neovim']

    assert.are.equal('error', result.status)
  end)

  it('treats a missing toolchain as ok because it downloads on demand', function()
    local result = by_name(health.evaluate(env({ toolchain_installed = false }))).toolchain

    assert.are.equal('ok', result.status)
    assert.is_truthy(result.message:find('download', 1, true))
  end)
end)

describe('health.kotlin_parser_losses', function()
  local function losing(pattern)
    return function(source)
      return source:find(pattern, 1, true) and 1 or 2
    end
  end

  it('accepts a parser built from the current grammar', function()
    assert.are.same({}, health.kotlin_parser_losses())
  end)

  it('reports a parser that loses the functions after an optional composable slot', function()
    local losses = health.kotlin_parser_losses(losing('@Composable (() -> Unit)?'))

    assert.are.equal(1, #losses)
    assert.is_truthy(losses[1]:find('@Composable (() -> Unit)?', 1, true))
  end)

  it('reports a parser that loses an annotated function with a visibility modifier', function()
    local losses = health.kotlin_parser_losses(losing('private fun'))

    assert.are.equal(1, #losses)
    assert.is_truthy(losses[1]:find('visibility modifier', 1, true))
  end)

  it('reports every kind of function a parser loses', function()
    local losses = health.kotlin_parser_losses(function()
      return 0
    end)

    assert.are.equal(2, #losses)
  end)
end)

describe('health.java_has_compiler', function()
  local function fake_java(script)
    local dir = vim.fn.tempname()
    vim.fn.mkdir(dir, 'p')
    local path = dir .. '/java'
    vim.fn.writefile(vim.split('#!/bin/sh\n' .. script, '\n'), path)
    vim.fn.setfperm(path, 'rwxr-xr-x')
    return path
  end

  it('finds the compiler module of a JDK', function()
    local java = fake_java([[printf 'java.base@21.0.2\njava.compiler@21.0.2\njdk.compiler@21.0.2\n']])

    assert.is_true(health.java_has_compiler(java))
  end)

  it('misses it in a JRE', function()
    local java = fake_java([[printf 'java.base@21.0.2\njava.compiler@21.0.2\n']])

    assert.is_false(health.java_has_compiler(java))
  end)

  it('cannot tell when java does not list its modules', function()
    assert.is_nil(health.java_has_compiler(fake_java('exit 1')))
  end)
end)

describe('health.probe', function()
  local function fake_java(modules)
    local dir = vim.fn.tempname()
    vim.fn.mkdir(dir, 'p')
    local path = dir .. '/java'
    local script = ([[#!/bin/sh
if [ "$1" = "--list-modules" ]; then printf '%s'; else echo 'openjdk version "21.0.2"' >&2; fi]]):format(modules)
    vim.fn.writefile(vim.split(script, '\n'), path)
    vim.fn.setfperm(path, 'rwxr-xr-x')
    return path
  end

  it('reports a java without a compiler as such', function()
    assert.is_false(health.probe({ java = fake_java('java.base@21.0.2\\n') }).java_compiler)
  end)

  it('reports a java with a compiler as such', function()
    assert.is_true(health.probe({ java = fake_java('java.base@21.0.2\\njdk.compiler@21.0.2\\n') }).java_compiler)
  end)
end)
