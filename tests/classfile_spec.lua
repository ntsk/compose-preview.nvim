local classfile = require('compose-preview.classfile')
local builder = dofile('tests/classfile_builder.lua')

local PREVIEW = 'Landroidx/compose/ui/tooling/preview/Preview;'
local COMPOSABLE = 'Landroidx/compose/runtime/Composable;'

describe('classfile.parse', function()
  it('reads the name of the class and of each method', function()
    local parsed = classfile.parse(builder.class({
      name = 'com/example/FooKt',
      methods = { { name = 'First' }, { name = 'Second', descriptor = '(I)V' } },
    }))

    assert.are.equal('com/example/FooKt', parsed.name)
    assert.are.same({
      { name = 'First', annotations = {} },
      { name = 'Second', annotations = {} },
    }, parsed.methods)
  end)

  it('reads the annotations of a method, kept at run time or not', function()
    local parsed = classfile.parse(builder.class({
      name = 'p/FooKt',
      methods = {
        {
          name = 'A',
          code = true,
          visible = { 'Lcom/example/Previews;' },
          invisible = { PREVIEW, COMPOSABLE },
        },
      },
    }))

    assert.are.same({
      'com.example.Previews',
      'androidx.compose.ui.tooling.preview.Preview',
      'androidx.compose.runtime.Composable',
    }, parsed.methods[1].annotations)
  end)

  it('reads past every kind of annotation value', function()
    local parsed = classfile.parse(builder.class({
      name = 'p/FooKt',
      methods = {
        {
          name = 'A',
          invisible = {
            {
              'Landroidx/compose/ui/tooling/preview/Preview$Container;',
              values = {
                {
                  'value',
                  {
                    '[',
                    {
                      { '@', { PREVIEW, values = { { 'name', { 's', 'one' } }, { 'widthDp', { 'I', 320 } } } } },
                      { '@', { PREVIEW, values = { { 'showBackground', { 'Z', 1 } } } } },
                    },
                  },
                },
              },
            },
            {
              'Lp/Every;',
              values = {
                { 'kind', { 'e', 'Lp/Kind;', 'LARGE' } },
                { 'type', { 'c', 'Lp/Provider;' } },
                { 'scale', { 'F', 1 } },
                { 'letter', { 'C', 65 } },
                { 'empty', { '[', {} } },
              },
            },
            COMPOSABLE,
          },
        },
        { name = 'B', invisible = { COMPOSABLE } },
      },
    }))

    assert.are.same({
      {
        name = 'A',
        annotations = {
          'androidx.compose.ui.tooling.preview.Preview$Container',
          'p.Every',
          'androidx.compose.runtime.Composable',
        },
      },
      { name = 'B', annotations = { 'androidx.compose.runtime.Composable' } },
    }, parsed.methods)
  end)

  it('reads past every kind of constant', function()
    local u1, u2, u4 = builder.u1, builder.u2, builder.u4
    local parsed = classfile.parse(builder.class({
      name = 'p/FooKt',
      constants = {
        { u1(1) .. u2(3) .. 'abc' },
        { u1(3) .. u4(7) },
        { u1(4) .. u4(7) },
        { u1(5) .. u4(0) .. u4(7), wide = true },
        { u1(6) .. u4(0) .. u4(7), wide = true },
        { u1(7) .. u2(1) },
        { u1(8) .. u2(1) },
        { u1(9) .. u2(6) .. u2(1) },
        { u1(10) .. u2(6) .. u2(1) },
        { u1(11) .. u2(6) .. u2(1) },
        { u1(12) .. u2(1) .. u2(1) },
        { u1(15) .. u1(1) .. u2(1) },
        { u1(16) .. u2(1) },
        { u1(17) .. u2(0) .. u2(1) },
        { u1(18) .. u2(0) .. u2(1) },
        { u1(19) .. u2(1) },
        { u1(20) .. u2(1) },
      },
      methods = { { name = 'A', invisible = { PREVIEW } } },
    }))

    assert.are.same({ { name = 'A', annotations = { 'androidx.compose.ui.tooling.preview.Preview' } } }, parsed.methods)
  end)

  it('reads past interfaces, fields and the annotations of the class', function()
    local parsed = classfile.parse(builder.class({
      name = 'p/FooKt',
      interfaces = { 'java/lang/Runnable', 'java/io/Serializable' },
      fields = { { name = 'value', descriptor = 'I', invisible = { 'Lp/OnField;' } } },
      invisible = { 'Lp/OnClass;' },
      methods = { { name = 'A', code = true, invisible = { PREVIEW } } },
    }))

    assert.are.same({ { name = 'A', annotations = { 'androidx.compose.ui.tooling.preview.Preview' } } }, parsed.methods)
  end)

  it('gives nothing for bytes that are not a class', function()
    assert.is_nil(classfile.parse(''))
    assert.is_nil(classfile.parse('left behind by another build'))
    assert.is_nil(classfile.parse('\202\254\186\190'))
  end)

  it('gives nothing, without an error, for a class cut off anywhere', function()
    local bytes = builder.class({
      name = 'p/FooKt',
      fields = { { name = 'value', descriptor = 'I' } },
      methods = {
        {
          name = 'A',
          code = true,
          visible = { 'Lp/Marker;' },
          invisible = { { PREVIEW, values = { { 'name', { 's', 'one' } } } }, COMPOSABLE },
        },
      },
    })

    for length = 0, #bytes - 1 do
      local ok, parsed = pcall(classfile.parse, bytes:sub(1, length))

      assert.is_true(ok, ('length %d: %s'):format(length, tostring(parsed)))
      assert.is_nil(parsed, ('length %d'):format(length))
    end
  end)
end)
