local compiled = require('compose-preview.compiled')
local scanner = require('compose-preview.scanner')
local builder = dofile('tests/classfile_builder.lua')

local PREVIEW = 'Landroidx/compose/ui/tooling/preview/Preview;'
local CONTAINER = 'Landroidx/compose/ui/tooling/preview/Preview$Container;'
local COMPOSABLE = 'Landroidx/compose/runtime/Composable;'
local TARGET = 'Landroidx/compose/runtime/ComposableTarget;'
local KEY = 'Landroidx/compose/runtime/internal/FunctionKeyMeta;'

local function method(name, ...)
  return { name = name, invisible = { ... } }
end

local function parsed(...)
  return require('compose-preview.classfile').parse(builder.class({ name = 'p/FooKt', methods = { ... } }))
end

describe('compiled.candidates', function()
  it('names the methods that carry a preview', function()
    local names = compiled.candidates(
      parsed(
        method('Direct', PREVIEW, COMPOSABLE, TARGET, KEY),
        method('Repeated', CONTAINER, COMPOSABLE),
        method('Plain', COMPOSABLE, TARGET, KEY),
        method('helper')
      )
    )

    assert.are.same({ 'Direct', 'Repeated' }, names)
  end)

  it('names a composable with an annotation that may stand for previews', function()
    local names = compiled.candidates(
      parsed(
        method('Themed', 'Lcom/example/ThemePreviews;', COMPOSABLE, TARGET, KEY),
        method('LightDark', 'Landroidx/compose/ui/tooling/preview/PreviewLightDark;', COMPOSABLE),
        method('NotComposable', 'Lcom/example/ThemePreviews;')
      )
    )

    assert.are.same({ 'LightDark', 'Themed' }, names)
  end)

  it('leaves out a composable with annotations that never stand for previews', function()
    local names = compiled.candidates(
      parsed(
        method('Returning', 'Lorg/jetbrains/annotations/NotNull;', COMPOSABLE),
        method('Old', 'Lkotlin/Deprecated;', 'Ljava/lang/Deprecated;', COMPOSABLE),
        method('Opted', 'Landroidx/compose/material3/ExperimentalMaterial3Api;', COMPOSABLE),
        method('Stable', 'Landroidx/compose/runtime/Stable;', COMPOSABLE)
      )
    )

    assert.are.same({}, names)
  end)

  it('gives the name written in the source for a mangled method', function()
    local names =
      compiled.candidates(parsed(method('Sized-8Feqmps', PREVIEW, COMPOSABLE), method('Sized-8Feqmps', PREVIEW)))

    assert.are.same({ 'Sized' }, names)
  end)
end)

describe('compiled.missed', function()
  local directory

  before_each(function()
    directory = vim.fn.tempname()
    vim.fn.mkdir(directory .. '/classes/com/example', 'p')
  end)

  after_each(function()
    vim.fn.delete(directory, 'rf')
  end)

  local SOURCE = [[
package com.example

@Preview
@Composable
fun Read() {}

@ThemePreviews
@Composable
fun Unresolved() {}

fun helper() {}
]]

  local function write(bytes)
    local file = assert(io.open(directory .. '/classes/com/example/FooKt.class', 'wb'))
    file:write(bytes)
    file:close()
  end

  local function class(...)
    return builder.class({ name = 'com/example/FooKt', methods = { ... } })
  end

  local function missed()
    local inspection = scanner.inspect(SOURCE, 'Foo.kt')
    return compiled.missed(inspection, { directory .. '/absent', directory .. '/some.jar', directory .. '/classes' })
  end

  it('is empty when every preview of the class was read', function()
    write(
      class(
        method('Read', PREVIEW, COMPOSABLE),
        method('Unresolved', 'Lcom/example/ThemePreviews;', COMPOSABLE),
        method('helper')
      )
    )

    assert.are.same({}, missed())
  end)

  it('names the previews of the class that were not read', function()
    write(
      class(
        method('Read', PREVIEW, COMPOSABLE),
        method('Swallowed', PREVIEW, COMPOSABLE),
        method('AlsoGone', 'Lcom/example/ThemePreviews;', COMPOSABLE)
      )
    )

    assert.are.same({ 'AlsoGone', 'Swallowed' }, missed())
  end)

  it('is empty when the class is not there', function()
    assert.are.same({}, missed())
  end)

  it('is empty when the class cannot be read', function()
    write('left behind by another build')

    assert.are.same({}, missed())
  end)

  it('is empty without a class path', function()
    assert.are.same({}, compiled.missed(scanner.inspect(SOURCE, 'Foo.kt'), nil))
  end)
end)

describe('compiled.describe', function()
  it('says nothing when nothing was missed', function()
    assert.is_nil(compiled.describe({}))
  end)

  it('names one function', function()
    assert.are.equal(
      'Swallowed has a preview in the compiled class that was not read from the source',
      compiled.describe({ 'Swallowed' })
    )
  end)

  it('names several functions', function()
    assert.are.equal(
      'A, B and C have previews in the compiled class that were not read from the source',
      compiled.describe({ 'A', 'B', 'C' })
    )
  end)
end)
