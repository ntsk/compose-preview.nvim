local scanner = require('compose-preview.scanner')

describe('scanner.scan without a parser', function()
  it('returns nil and a message naming the missing parser', function()
    local previews, err = scanner.scan('', 'Foo.kt', 'no_such_language')

    assert.is_nil(previews)
    assert.is_string(err)
    assert.is_truthy(err:find('no_such_language', 1, true))
  end)
end)

describe('scanner.scan', function()
  it('builds methodFQN from package and file name', function()
    local src = [[
package com.example.app

import androidx.compose.runtime.Composable
import androidx.compose.ui.tooling.preview.Preview

@Preview
@Composable
fun Greeting() {
}
]]
    local previews = scanner.scan(src, 'MainActivity.kt')

    assert.are.equal(1, #previews)
    assert.are.equal('Greeting', previews[1].name)
    assert.are.equal('com.example.app.MainActivityKt.Greeting', previews[1].method_fqn)
    assert.are.equal(8, previews[1].line)
  end)

  it('uses only the file class name when there is no package declaration', function()
    local src = [[
@Preview
@Composable
fun Greeting() {
}
]]
    local previews = scanner.scan(src, 'Foo.kt')

    assert.are.equal(1, #previews)
    assert.are.equal('FooKt.Greeting', previews[1].method_fqn)
  end)

  it('ignores functions without @Preview', function()
    local src = [[
package com.example

@Composable
fun NotAPreview() {
}

fun plain() {
}
]]
    assert.are.same({}, scanner.scan(src, 'Foo.kt'))
  end)

  it('extracts @Preview arguments as params', function()
    local src = [[
package com.example

@Preview(name = "Dark", showBackground = true, widthDp = 320)
@Composable
fun Greeting() {
}
]]
    local previews = scanner.scan(src, 'Foo.kt')

    assert.are.equal(1, #previews)
    assert.are.same({
      name = 'Dark',
      showBackground = 'true',
      widthDp = '320',
    }, previews[1].params)
  end)

  it('yields an empty params table for a bare @Preview', function()
    local src = [[
package com.example

@Preview
@Composable
fun Greeting() {
}
]]
    assert.are.same({}, scanner.scan(src, 'Foo.kt')[1].params)
  end)

  it('picks up every @Preview function', function()
    local src = [[
package com.example

@Preview
@Composable
fun First() {
}

@Composable
fun Helper() {
}

@Preview(showBackground = true)
@Composable
fun Second() {
}
]]
    local previews = scanner.scan(src, 'Foo.kt')

    assert.are.equal(2, #previews)
    assert.are.equal('First', previews[1].name)
    assert.are.equal('Second', previews[2].name)
  end)

  it('emits a separate entry per @Preview on one function', function()
    local src = [[
package com.example

@Preview(name = "Light")
@Preview(name = "Dark", uiMode = 32)
@Composable
fun Greeting() {
}
]]
    local previews = scanner.scan(src, 'Foo.kt')

    assert.are.equal(2, #previews)
    assert.are.equal('com.example.FooKt.Greeting', previews[1].method_fqn)
    assert.are.equal('com.example.FooKt.Greeting', previews[2].method_fqn)
    assert.are.equal('Light', previews[1].params.name)
    assert.are.equal('Dark', previews[2].params.name)
  end)

  it('has no method_params for a preview without parameters', function()
    local src = [[
package com.example

@Preview
@Composable
fun Greeting() {
}
]]
    assert.are.same({}, scanner.scan(src, 'Foo.kt')[1].method_params)
  end)

  it('resolves a @PreviewParameter provider through imports', function()
    local src = [[
package com.example

import com.example.provider.MyProvider

@Preview
@Composable
fun Greeting(@PreviewParameter(MyProvider::class) state: UiState) {
}
]]
    local previews = scanner.scan(src, 'Foo.kt')

    assert.are.same({ { provider = 'com.example.provider.MyProvider' } }, previews[1].method_params)
  end)

  it('falls back to the file package when the provider is not imported', function()
    local src = [[
package com.example.ui

@Preview
@Composable
fun Greeting(@PreviewParameter(LocalProvider::class) state: UiState) {
}
]]
    local previews = scanner.scan(src, 'Foo.kt')

    assert.are.equal('com.example.ui.LocalProvider', previews[1].method_params[1].provider)
  end)

  it('keeps an already qualified provider reference', function()
    local src = [[
package com.example

@Preview
@Composable
fun Greeting(@PreviewParameter(com.other.Provider::class) state: UiState) {
}
]]
    local previews = scanner.scan(src, 'Foo.kt')

    assert.are.equal('com.other.Provider', previews[1].method_params[1].provider)
  end)

  it('captures the limit argument', function()
    local src = [[
package com.example

@Preview
@Composable
fun Greeting(@PreviewParameter(P::class, limit = 3) state: UiState) {
}
]]
    local previews = scanner.scan(src, 'Foo.kt')

    assert.are.equal('3', previews[1].method_params[1].limit)
  end)

  it('collects one entry per annotated parameter', function()
    local src = [[
package com.example

@Preview
@Composable
fun Greeting(
    @PreviewParameter(A::class) first: X,
    @PreviewParameter(B::class) second: Y,
) {
}
]]
    local previews = scanner.scan(src, 'Foo.kt')

    assert.are.equal(2, #previews[1].method_params)
    assert.are.equal('com.example.A', previews[1].method_params[1].provider)
    assert.are.equal('com.example.B', previews[1].method_params[2].provider)
  end)

  it('ignores parameters without @PreviewParameter', function()
    local src = [[
package com.example

@Preview
@Composable
fun Greeting(plain: String, @PreviewParameter(P::class) state: UiState) {
}
]]
    local previews = scanner.scan(src, 'Foo.kt')

    assert.are.equal(1, #previews[1].method_params)
    assert.are.equal('com.example.P', previews[1].method_params[1].provider)
  end)

  it('expands @PreviewLightDark into a light and a dark preview', function()
    local src = [[
package com.example

@PreviewLightDark
@Composable
fun Greeting() {
}
]]
    local previews = scanner.scan(src, 'Foo.kt')

    assert.are.equal(2, #previews)
    assert.are.equal('Light', previews[1].params.name)
    assert.are.equal('Dark', previews[2].params.name)
    assert.are.equal('33', previews[2].params.uiMode)
    assert.are.equal('com.example.FooKt.Greeting', previews[1].method_fqn)
  end)

  it('expands @PreviewFontScale into every scale', function()
    local src = [[
@PreviewFontScale
@Composable
fun Greeting() {
}
]]
    local previews = scanner.scan(src, 'Foo.kt')

    assert.are.equal(7, #previews)
    assert.are.equal('85%', previews[1].params.name)
    assert.are.equal('0.85', previews[1].params.fontScale)
  end)

  it('expands @PreviewDynamicColors into every wallpaper', function()
    local src = [[
@PreviewDynamicColors
@Composable
fun Greeting() {
}
]]
    local previews = scanner.scan(src, 'Foo.kt')

    assert.are.equal(4, #previews)
    assert.are.equal('Red', previews[1].params.name)
    assert.are.equal('0', previews[1].params.wallpaper)
  end)

  it('expands @PreviewScreenSizes into every device', function()
    local src = [[
@PreviewScreenSizes
@Composable
fun Greeting() {
}
]]
    local previews = scanner.scan(src, 'Foo.kt')

    assert.are.equal(5, #previews)
    assert.are.equal('Phone', previews[1].params.name)
    assert.are.equal('true', previews[1].params.showSystemUi)
    assert.is_truthy(previews[1].params.device:find('reference_phone', 1, true))
  end)

  it('combines a multipreview annotation with a plain @Preview', function()
    local src = [[
@Preview(name = "Default")
@PreviewLightDark
@Composable
fun Greeting() {
}
]]
    local previews = scanner.scan(src, 'Foo.kt')

    assert.are.equal(3, #previews)
    assert.are.equal('Default', previews[1].params.name)
    assert.are.equal('Light', previews[2].params.name)
    assert.are.equal('Dark', previews[3].params.name)
  end)

  it('builds the file class name for snake_case file names', function()
    local src = [[
@Preview
@Composable
fun Greeting() {
}
]]
    local previews = scanner.scan(src, 'my_screen.kt')

    assert.are.equal('My_screenKt.Greeting', previews[1].method_fqn)
  end)
end)

describe('scanner.inspect', function()
  it('returns nil and a message naming the missing parser', function()
    local inspection, err = scanner.inspect('', 'Foo.kt', 'no_such_language')

    assert.is_nil(inspection)
    assert.is_truthy(err:find('no_such_language', 1, true))
  end)

  it('returns the same previews as scan', function()
    local src = [[
package com.example

@Preview(name = "Default")
@PreviewLightDark
@Composable
fun Greeting() {
}
]]
    local inspection = scanner.inspect(src, 'Foo.kt')

    assert.are.same(scanner.scan(src, 'Foo.kt'), inspection.previews)
    assert.are.same({}, inspection.unresolved)
  end)

  it('reports a composable whose annotation it does not know', function()
    local src = [[
package com.example

@ThemePreviews
@Composable
fun Greeting() {
}
]]
    local inspection = scanner.inspect(src, 'Foo.kt')

    assert.are.same({}, inspection.previews)
    assert.are.same({
      {
        name = 'Greeting',
        method_fqn = 'com.example.FooKt.Greeting',
        line = 5,
        annotations = { 'ThemePreviews' },
        slots = { { unknown = true } },
        method_params = {},
      },
    }, inspection.unresolved)
  end)

  it('lists every unknown annotation on a function', function()
    local src = [[
@ThemePreviews
@DevicePreviews
@Composable
fun Greeting() {
}
]]
    local inspection = scanner.inspect(src, 'Foo.kt')

    assert.are.same({ 'ThemePreviews', 'DevicePreviews' }, inspection.unresolved[1].annotations)
    assert.are.same({ { unknown = true }, { unknown = true } }, inspection.unresolved[1].slots)
  end)

  it('uses the simple name of a qualified annotation', function()
    local src = [[
@com.example.previews.ThemePreviews
@Composable
fun Greeting() {
}
]]
    local inspection = scanner.inspect(src, 'Foo.kt')

    assert.are.same({ 'ThemePreviews' }, inspection.unresolved[1].annotations)
  end)

  it('keeps the previews it could resolve next to the unknown annotation', function()
    local src = [[
@Preview(name = "Default")
@ThemePreviews
@Composable
fun Greeting() {
}
]]
    local inspection = scanner.inspect(src, 'Foo.kt')

    assert.are.equal(1, #inspection.previews)
    assert.are.equal('Default', inspection.previews[1].params.name)
    assert.are.same({ 'ThemePreviews' }, inspection.unresolved[1].annotations)
    assert.are.same({ { preview = 1 }, { unknown = true } }, inspection.unresolved[1].slots)
  end)

  it('records an unknown annotation before a resolved preview', function()
    local src = [[
@ThemePreviews
@Preview(name = "Direct")
@Composable
fun Greeting() {
}
]]
    local inspection = scanner.inspect(src, 'Foo.kt')

    assert.are.same({ { unknown = true }, { preview = 1 } }, inspection.unresolved[1].slots)
  end)

  it('counts each expanded multipreview preview in the slots', function()
    local src = [[
@PreviewLightDark
@ThemePreviews
@Composable
fun Greeting() {
}
]]
    local inspection = scanner.inspect(src, 'Foo.kt')

    assert.are.equal(2, #inspection.previews)
    assert.are.same({
      { preview = 1 },
      { preview = 2 },
      { unknown = true },
    }, inspection.unresolved[1].slots)
  end)

  it('ignores annotations that are never previews', function()
    local src = [[
@OptIn(ExperimentalMaterial3Api::class)
@Suppress("unused")
@SuppressLint("NewApi")
@VisibleForTesting
@Deprecated("old")
@Stable
@ReadOnlyComposable
@NonRestartableComposable
@Composable
fun Greeting() {
}
]]
    local inspection = scanner.inspect(src, 'Foo.kt')

    assert.are.same({}, inspection.unresolved)
  end)

  it('ignores opt-in markers', function()
    local src = [[
@ExperimentalMaterial3Api
@ExperimentalFoundationApi
@InternalComposeApi
@Composable
fun Greeting() {
}
]]
    local inspection = scanner.inspect(src, 'Foo.kt')

    assert.are.same({}, inspection.unresolved)
  end)

  it('ignores an opt-in marker that is only recognisable by its prefix', function()
    local src = [[
@ExperimentalLayout
@Composable
fun Greeting() {
}
]]
    local inspection = scanner.inspect(src, 'Foo.kt')

    assert.are.same({}, inspection.unresolved)
  end)

  it('ignores annotations imported from packages that hold no previews', function()
    local src = [[
package com.example

import androidx.annotation.RestrictTo
import androidx.compose.runtime.SomethingNew
import androidx.compose.ui.UiComposable
import androidx.glance.GlanceComposable
import kotlinx.coroutines.FlowPreview

@RestrictTo(RestrictTo.Scope.LIBRARY)
@SomethingNew
@UiComposable
@GlanceComposable
@FlowPreview
@SuppressWarnings("unused")
@Composable
fun Greeting() {
}
]]
    local inspection = scanner.inspect(src, 'Foo.kt')

    assert.are.same({}, inspection.unresolved)
  end)

  it('still reports multipreviews that androidx ships outside the built-in four', function()
    local src = [[
package com.example

import androidx.wear.tooling.preview.devices.WearPreviewDevices

@WearPreviewDevices
@Composable
fun Greeting() {
}
]]
    local inspection = scanner.inspect(src, 'Foo.kt')

    assert.are.same({ 'WearPreviewDevices' }, inspection.unresolved[1].annotations)
  end)

  it('reports an annotation named like a preview even when it looks like a marker', function()
    local src = [[
@ExperimentalThemePreviews
@Composable
fun Greeting() {
}
]]
    local inspection = scanner.inspect(src, 'Foo.kt')

    assert.are.same({ 'ExperimentalThemePreviews' }, inspection.unresolved[1].annotations)
  end)

  it('names an annotation with type arguments after the annotation, not the argument', function()
    local src = [[
@Destination<RootGraph>(start = true)
@Composable
fun Greeting() {
}
]]
    local inspection = scanner.inspect(src, 'Foo.kt')

    assert.are.same({ 'Destination' }, inspection.unresolved[1].annotations)
  end)

  it('ignores unknown annotations on functions that are not composable', function()
    local src = [[
@ThemePreviews
fun helper() {
}
]]
    local inspection = scanner.inspect(src, 'Foo.kt')

    assert.are.same({}, inspection.unresolved)
  end)

  it('carries @PreviewParameter providers on unresolved functions', function()
    local src = [[
package com.example

@ThemePreviews
@Composable
fun Greeting(@PreviewParameter(NameProvider::class) name: String) {
}
]]
    local inspection = scanner.inspect(src, 'Foo.kt')

    assert.are.same({ { provider = 'com.example.NameProvider' } }, inspection.unresolved[1].method_params)
  end)
end)

describe('scanner.inspect on a file the parser cannot read completely', function()
  -- The brace that is never closed turns every function after it into a local
  -- one, whichever grammar reads it. The construct that does this in practice,
  -- a parameter typed `@Composable (() -> Unit)?`, only trips some grammars.
  local unparseable = [[
package com.example

@Preview
@Composable
fun BeforePreview() {
}

class Holder {
    fun Member() {
    }
}

@Composable
fun Button() {
    if (true) {
}

@Preview
@Composable
private fun ButtonPreview() {
}

@Preview
@Composable
fun <T> GenericPreview() {
}
]]

  it('says the scan is incomplete when a function is missing from the tree', function()
    local inspection = scanner.inspect(unparseable, 'Foo.kt')

    assert.are.equal(1, #inspection.previews)
    assert.is_true(inspection.incomplete)
  end)

  it('says the scan is complete when the file parses', function()
    local inspection = scanner.inspect(
      [[
package com.example

@Preview
@Composable
fun Greeting() {
}
]],
      'Foo.kt'
    )

    assert.is_false(inspection.incomplete)
    assert.are.same({}, inspection.declared)
  end)

  it('trusts the scan when a syntax error hides no function', function()
    local inspection = scanner.inspect(
      [[
package com.example

@Composable
fun Theme(content: @Composable () -> Unit) {
}

val broken = = 1

@Preview
@Composable
fun Greeting() {
}
]],
      'Foo.kt'
    )

    assert.are.equal(1, #inspection.previews)
    assert.is_false(inspection.incomplete)
    assert.are.same({}, inspection.declared)
  end)

  it('names the class the functions of the file compile into', function()
    assert.are.equal('com.example.FooKt', scanner.inspect(unparseable, 'Foo.kt').class_fqn)
    assert.are.equal('FooKt', scanner.inspect('fun Greeting() {}\n', 'Foo.kt').class_fqn)
  end)

  it('finds the line of every top-level function in the text', function()
    local inspection = scanner.inspect(unparseable, 'Foo.kt')

    assert.are.same({
      BeforePreview = 5,
      Button = 14,
      ButtonPreview = 20,
      GenericPreview = 25,
    }, inspection.declared)
  end)

  it('keeps the first line when a name is declared twice', function()
    local inspection = scanner.inspect(
      [[
fun Card() {
    if (true) {
}

fun Card(name: String) {
}
]],
      'Foo.kt'
    )

    assert.is_true(inspection.incomplete)
    assert.are.same({ Card = 1 }, inspection.declared)
  end)
end)
