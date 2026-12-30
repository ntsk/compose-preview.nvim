local scanner = require('compose-preview.scanner')

describe('scanner without a treesitter parser', function()
  local original

  before_each(function()
    original = vim.treesitter.get_string_parser
    vim.treesitter.get_string_parser = function()
      error('no parser for kotlin')
    end
  end)

  after_each(function()
    vim.treesitter.get_string_parser = original
  end)

  it('still reads the previews', function()
    local src = 'package com.example\n\n@Preview\n@Composable\nfun GreetingPreview() {}\n'
    local previews = scanner.scan(src, 'Foo.kt')

    assert.are.equal(1, #previews)
    assert.are.equal('com.example.FooKt.GreetingPreview', previews[1].method_fqn)
  end)

  it('still inspects the file', function()
    local src = '@Themes\n@Composable\nfun GreetingPreview() {}\n'
    local inspection = scanner.inspect(src, 'Foo.kt')

    assert.are.equal(1, #inspection.unresolved)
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

describe('scanner.inspect on a file with @file:JvmName', function()
  local function fqn_of(header)
    local src = header .. [[

package com.example

@Preview
@Composable
fun Greeting() {
}
]]
    return scanner.scan(src, 'Foo.kt')[1].method_fqn
  end

  it('uses the name for the class', function()
    assert.are.equal('com.example.Previews.Greeting', fqn_of('@file:JvmName("Previews")'))
  end)

  it('reads a fully qualified annotation with a named argument', function()
    assert.are.equal('com.example.Previews.Greeting', fqn_of('@file:kotlin.jvm.JvmName(name = "Previews")'))
  end)

  it('reads the annotation from a bracketed list', function()
    assert.are.equal('com.example.Previews.Greeting', fqn_of('@file:[JvmName("Previews") JvmMultifileClass]'))
  end)

  it('reads the annotation among other file annotations', function()
    assert.are.equal(
      'com.example.Previews.Greeting',
      fqn_of('@file:Suppress("unused")\n@file:JvmName("Previews")\n@file:OptIn(Experimental::class)')
    )
  end)

  it('keeps the file name for other file annotations', function()
    assert.are.equal('com.example.FooKt.Greeting', fqn_of('@file:Suppress("JvmName")'))
  end)

  it('uses the name without a package', function()
    local src = [[
@file:JvmName("Previews")

@Preview
@Composable
fun Greeting() {
}
]]
    assert.are.equal('Previews.Greeting', scanner.scan(src, 'Foo.kt')[1].method_fqn)
  end)

  it('uses the name for a composable whose annotation it does not know', function()
    local src = [[
@file:JvmName("Previews")

package com.example

@ThemePreviews
@Composable
fun Greeting() {
}
]]
    assert.are.equal('com.example.Previews.Greeting', scanner.inspect(src, 'Foo.kt').unresolved[1].method_fqn)
  end)
end)

describe('scanner.inspect on annotations in brackets', function()
  local function inspect(annotations)
    return scanner.inspect('package com.example\n\n' .. annotations .. '\nfun Greeting() {\n}\n', 'Foo.kt')
  end

  it('reports an unknown annotation written before Composable', function()
    local inspection = inspect('@[ThemePreviews Composable]')

    assert.are.same({ 'ThemePreviews' }, inspection.unresolved[1].annotations)
  end)

  it('reports an unknown annotation written after Composable', function()
    local inspection = inspect('@[Composable ThemePreviews]')

    assert.are.same({ 'ThemePreviews' }, inspection.unresolved[1].annotations)
  end)

  it('reads a preview written after Composable', function()
    local inspection = inspect('@[Composable Preview(name = "Bracketed")]')

    assert.are.same(
      { { name = 'Bracketed' } },
      vim.tbl_map(function(preview)
        return preview.params
      end, inspection.previews)
    )
    assert.are.same({}, inspection.unresolved)
  end)

  it('reads every preview in the brackets', function()
    local inspection = inspect('@[Preview(name = "First") PreviewLightDark Composable]')

    assert.are.same(
      { 'First', 'Light', 'Dark' },
      vim.tbl_map(function(preview)
        return preview.params.name
      end, inspection.previews)
    )
  end)

  it('does not take a function for composable without Composable in the brackets', function()
    local inspection = inspect('@[ThemePreviews Stable]')

    assert.are.same({}, inspection.unresolved)
  end)
end)

describe('scanner.inspect on aliased and qualified annotations', function()
  local function inspect(imports, annotations, parameters)
    local src = ('package com.example\n\n%s\n\n%s\nfun Greeting(%s) {\n}\n'):format(
      imports,
      annotations,
      parameters or ''
    )
    return scanner.inspect(src, 'Foo.kt')
  end

  it('ignores an alias of an annotation from a package that holds no previews', function()
    local inspection = inspect('import androidx.annotation.RestrictTo as R', '@R(R.Scope.LIBRARY)\n@Composable')

    assert.are.same({}, inspection.unresolved)
  end)

  it('ignores an alias of an annotation that is never a preview', function()
    local inspection = inspect('import com.example.annotations.Stable as S', '@S\n@Composable')

    assert.are.same({}, inspection.unresolved)
  end)

  it('reports a multipreview whose alias looks like an annotation that is never a preview', function()
    local inspection = inspect('import com.example.previews.ThemePreviews as Keep', '@Keep\n@Composable')

    assert.are.same({ 'Keep' }, inspection.unresolved[1].annotations)
  end)

  it('reads a preview through an alias', function()
    local inspection =
      inspect('import androidx.compose.ui.tooling.preview.Preview as P', '@P(name = "Aliased")\n@Composable')

    assert.are.same({ name = 'Aliased' }, inspection.previews[1].params)
    assert.are.same({}, inspection.unresolved)
  end)

  it('expands a built-in multipreview through an alias', function()
    local inspection =
      inspect('import androidx.compose.ui.tooling.preview.PreviewLightDark as LightDark', '@LightDark\n@Composable')

    assert.are.equal(2, #inspection.previews)
    assert.are.same({}, inspection.unresolved)
  end)

  it('recognises Composable through an alias', function()
    local inspection = inspect('import androidx.compose.runtime.Composable as C', '@ThemePreviews\n@C')

    assert.are.same({ 'ThemePreviews' }, inspection.unresolved[1].annotations)
  end)

  it('ignores a qualified annotation from a package that holds no previews', function()
    local inspection = inspect('', '@androidx.annotation.RestrictTo(RestrictTo.Scope.LIBRARY)\n@Composable')

    assert.are.same({}, inspection.unresolved)
  end)

  it('does not take the package of a star import for an imported name', function()
    local inspection = inspect('import androidx.annotation.*', '@annotation\n@Composable')

    assert.are.same({ 'annotation' }, inspection.unresolved[1].annotations)
  end)

  it('resolves a @PreviewParameter provider through an alias', function()
    local inspection = inspect(
      'import com.example.provider.MyProvider as Names',
      '@Preview\n@Composable',
      '@PreviewParameter(Names::class) name: String'
    )

    assert.are.same({ { provider = 'com.example.provider.MyProvider' } }, inspection.previews[1].method_params)
  end)
end)

describe('scanner.inspect on what the parser did not take for a declaration', function()
  it('reports the line of an annotated expression at the top of the file', function()
    local src = [[
package com.example

@Preview
@Composable
lost()

@Preview
@Composable
fun KeptPreview() {}
]]
    local inspection = scanner.inspect(src, 'Foo.kt')

    assert.are.same({ 3 }, inspection.misparsed)
    assert.are.equal(1, #inspection.previews)
  end)

  it('reports every one of them', function()
    local src = '@A\nfirst()\n\n@A\nfun kept() {}\n\n@A\nsecond()\n'
    local inspection = scanner.inspect(src, 'Foo.kt')

    assert.are.same({ 1, 7 }, inspection.misparsed)
  end)

  it('reports nothing for a file of declarations', function()
    local src = [[
package com.example

@Suppress("unused")
val answer = 42

@Preview
@Composable
private fun FirstPreview() {}

@Preview
@Composable
private fun SecondPreview() {}
]]
    local inspection = scanner.inspect(src, 'Foo.kt')

    assert.are.same({}, inspection.misparsed)
  end)
end)

describe('scanner.describe_misparsed', function()
  it('says nothing when nothing was misparsed', function()
    assert.is_nil(scanner.describe_misparsed({}))
  end)

  it('names the line and what is missing', function()
    local message = scanner.describe_misparsed({ 12 })

    assert.is_truthy(message:find('line 12 ', 1, true))
    assert.is_truthy(message:find('previews', 1, true))
    assert.is_nil(message:find('parser', 1, true))
  end)

  it('names every line', function()
    local message = scanner.describe_misparsed({ 12, 30, 41 })

    assert.is_truthy(message:find('lines 12, 30 and 41 ', 1, true))
  end)
end)

describe('scanner on source that is easy to misread', function()
  local HEAD = 'package com.example\n\n'

  local function names(body)
    local inspection = scanner.inspect(HEAD .. body, 'Foo.kt')
    assert.are.same({}, inspection.misparsed)
    return vim.tbl_map(function(preview)
      return preview.name
    end, inspection.previews)
  end

  it('reads a function with two annotations and a visibility modifier before another', function()
    local body = [[
@Preview
@Composable
private fun FirstPreview() {
    Item(Data.SHORT) {}
}

@Preview
@Composable
private fun SecondPreview() {
    Item(Data.LONG) {}
}
]]
    assert.are.same({ 'FirstPreview', 'SecondPreview' }, names(body))
  end)

  it('reads the function after a parameter that is an optional composable slot', function()
    local body = [[
@Composable
fun Card(content: @Composable (() -> Unit)? = null) {}

@Preview
@Composable
fun CardPreview() {}
]]
    assert.are.same({ 'CardPreview' }, names(body))
  end)

  it('reads the function after an annotation class with several annotations', function()
    local body = [[
@Themes
@PreviewLightDark
@Preview(name = "Wide", widthDp = WIDE)
annotation class GreetingPreviews

@Preview
@Composable
fun GreetingPreview() {}
]]
    assert.are.same({ 'GreetingPreview' }, names(body))
  end)

  it('does not count the brackets in strings', function()
    local body = [[
@Preview
@Composable
fun FirstPreview() {
    Text("an open brace { and a paren (")
    Text("a template ${names.joinToString { "{$it" }} here")
    Text('{'.toString() + '\'' + '"')
}

@Preview
@Composable
fun SecondPreview() {}
]]
    assert.are.same({ 'FirstPreview', 'SecondPreview' }, names(body))
  end)

  it('does not count the brackets in a raw string', function()
    local body = 'val json = """\n  { "open": "{{{", "quote": "\\"" \n  ${value("}")}\n"""\n\n'
      .. '@Preview\n@Composable\nfun AfterRawPreview() {}\n'
    assert.are.same({ 'AfterRawPreview' }, names(body))
  end)

  it('does not count the brackets in comments, nested ones included', function()
    local body = [[
// an open brace {
/* a block { with /* a nested { one */ still inside { */
@Preview
@Composable
fun AfterCommentsPreview() {
    // }
}

@Preview
@Composable
fun LastPreview() {}
]]
    assert.are.same({ 'AfterCommentsPreview', 'LastPreview' }, names(body))
  end)

  it('ignores a preview that is commented out or quoted', function()
    local body = [[
// @Preview
// @Composable
// fun LinePreview() {}

/*
@Preview
@Composable
fun BlockPreview() {}
*/

val sample = """
@Preview
@Composable
fun QuotedPreview() {}
"""

@Preview
@Composable
fun RealPreview() {}
]]
    assert.are.same({ 'RealPreview' }, names(body))
  end)

  it('reads functions with expression bodies', function()
    local body = [[
@Preview
@Composable
private fun FirstPreview() = Greeting("first")

@Preview
@Composable
private fun SecondPreview() =
    Greeting("second")
        .also { println(it) }

@Preview
@Composable
fun ThirdPreview() = MaterialTheme {
    Greeting("third")
}

@Preview
@Composable
fun LastPreview() = Greeting("a" +
    "b")
]]
    assert.are.same({ 'FirstPreview', 'SecondPreview', 'ThirdPreview', 'LastPreview' }, names(body))
  end)

  it('reads a function with type parameters, a receiver and a return type', function()
    local body = [[
@Preview
@Composable
fun <T : Comparable<T>> GenericPreview(): Unit where T : Any {}

@Preview
@Composable
fun ColumnScope.ReceiverPreview() {}

@Preview
@Composable
fun <K, V> Map<K, List<V>>.BothPreview(): Map<K, V>? = null

@Preview
@Composable
fun `quoted name`() {}
]]
    assert.are.same({ 'GenericPreview', 'ReceiverPreview', 'BothPreview', 'quoted name' }, names(body))
  end)

  it('reads the function after declarations of other kinds', function()
    local body = [[
const val WIDTH = 480

val title: String
    get() = "title"

var count = 0
    @Synchronized set

typealias Slot = @Composable () -> Unit

data class Item(val name: String) {
    @Preview
    @Composable
    fun NestedPreview() {}
}

object Samples {
    val first = Item("first")
}

sealed interface State

enum class Mode { Light, Dark }

fun interface Action {
    fun run()
}

@Preview
@Composable
fun AfterEverythingPreview() {}
]]
    assert.are.same({ 'AfterEverythingPreview' }, names(body))
  end)

  it('reads parameters with defaults that hold brackets and lambdas', function()
    local body = [[
@Preview
@Composable
fun SlotPreview(
    modifier: Modifier = Modifier.padding(8.dp),
    content: @Composable () -> Unit = { Text("{") },
    onClick: (Int) -> Unit = {},
) {
    content()
}

@Preview
@Composable
fun AfterSlotPreview() {}
]]
    assert.are.same({ 'SlotPreview', 'AfterSlotPreview' }, names(body))
  end)

  it('reads arguments that hold commas, brackets and line breaks', function()
    local src = HEAD
      .. [[
@Preview(
    name = "wide, (dark)",
    widthDp = max(320, 480),
    showBackground = true,
)
@Composable
fun ArgumentsPreview() {}
]]
    local previews = scanner.scan(src, 'Foo.kt')

    assert.are.equal(1, #previews)
    assert.are.same({ name = 'wide, (dark)', widthDp = 'max(320, 480)', showBackground = 'true' }, previews[1].params)
  end)

  it('gives the line of the name, counting the lines of strings and comments', function()
    local src = HEAD
      .. [[
/*
 * two
 * lines
 */
val text = """
one
two
"""

@Preview
@Composable
fun LinePreview() {}
]]
    local previews = scanner.scan(src, 'Foo.kt')

    assert.are.equal(14, previews[1].line)
  end)

  it('reads the package of a file that starts with a byte order mark', function()
    local src = '\239\187\191package com.example\n\n@Preview\n@Composable\nfun BomPreview() {}\n'
    local previews = scanner.scan(src, 'Foo.kt')

    assert.are.equal('com.example.FooKt.BomPreview', previews[1].method_fqn)
  end)

  it('reads a function with context parameters', function()
    local body = [[
@Preview
@Composable
context(scope: ColumnScope)
fun OwnLinePreview() {}

@Preview
@Composable
context(RowScope, BoxScope) private fun SameLinePreview() {}
]]
    assert.are.same({ 'OwnLinePreview', 'SameLinePreview' }, names(body))
  end)

  it('reads a function whose receiver is annotated or in parentheses', function()
    local body = [[
@Preview
@Composable
fun @receiver:Suppress("unused") String.AnnotatedPreview() {}

@Preview
@Composable
fun (() -> Unit).ParenthesisedPreview() {}
]]
    assert.are.same({ 'AnnotatedPreview', 'ParenthesisedPreview' }, names(body))
  end)

  it('reads a declaration that starts on the line another one ends on', function()
    local body = [[
val width = 480; @Preview @Composable fun AfterSemicolonPreview() {}

fun helper() {} @Preview @Composable fun AfterBlockPreview() {}

val choice = if (wide) { 1 } else { 2 }
val mapped = items.map { it } as List<Int>

@Preview
@Composable
fun LastPreview() {}
]]
    assert.are.same({ 'AfterSemicolonPreview', 'AfterBlockPreview', 'LastPreview' }, names(body))
  end)

  it('takes an annotated constructor on its own line for part of the class', function()
    local body = [[
class Repository
@Inject internal constructor(private val api: Api) {
    fun load() {}
}

@Preview
@Composable
fun AfterConstructorPreview() {}
]]
    assert.are.same({ 'AfterConstructorPreview' }, names(body))
  end)

  it('reads a file with Windows line endings', function()
    local src = 'package com.example\r\n\r\n@Preview\r\n@Composable\r\nfun CrlfPreview() {}\r\n'
    local previews = scanner.scan(src, 'Foo.kt')

    assert.are.equal('com.example.FooKt.CrlfPreview', previews[1].method_fqn)
    assert.are.equal(5, previews[1].line)
  end)
end)

describe('scanner on the ways to write annotation arguments', function()
  local HEAD = table.concat({
    'package p',
    '',
    'import androidx.compose.ui.tooling.preview.Preview',
    'import androidx.compose.ui.tooling.preview.PreviewParameter',
    'import q.Provider',
    'import q.Other as Renamed',
    '',
    '',
  }, '\n')

  local PREVIEWS = {
    { '@Preview(name = "a", widthDp = 100,)', { { name = 'a', widthDp = '100' } } },
    { '@Preview(name="b",widthDp=1)', { { name = 'b', widthDp = '1' } } },
    {
      '@Preview(\n    name = "multi",\n    widthDp = 100,\n    heightDp = 200\n)',
      { { name = 'multi', widthDp = '100', heightDp = '200' } },
    },
    { '@Preview(name = "a, b", group = "(g) {")', { { name = 'a, b', group = '(g) {' } } },
    { '@Preview(name = "a" + "b", showBackground = true)', { { name = '"a" + "b"', showBackground = 'true' } } },
    { '@Preview(name = """raw "name" here""")', { { name = 'raw "name" here' } } },
    { '@Preview(name = "${1}")', { { name = '${1}' } } },
    {
      '@Preview(uiMode = Configuration.UI_MODE_NIGHT_YES or Configuration.UI_MODE_TYPE_NORMAL)',
      { { uiMode = 'Configuration.UI_MODE_NIGHT_YES or Configuration.UI_MODE_TYPE_NORMAL' } },
    },
    {
      '@Preview(device = "spec:width=411dp,height=891dp", locale = "ja")',
      { { device = 'spec:width=411dp,height=891dp', locale = 'ja' } },
    },
    {
      '@Preview(device = Devices.PIXEL_4, fontScale = 1.5f, backgroundColor = 0xFF00FF00)',
      { { device = 'Devices.PIXEL_4', fontScale = '1.5f', backgroundColor = '0xFF00FF00' } },
    },
    { '@Preview(widthDp = WIDTH * 2, heightDp = max(1, 2))', { { widthDp = 'WIDTH * 2', heightDp = 'max(1, 2)' } } },
    { '@Preview("positional")', { {} } },
    { '@Preview(name = "x" /* why */, // note\n    widthDp = 1)', { { name = 'x', widthDp = '1' } } },
    { '@Preview (name = "spaced")', { { name = 'spaced' } } },
    { '@androidx.compose.ui.tooling.preview.Preview(name = "fqn")', { { name = 'fqn' } } },
    { '@Preview(name = "first")\n@Preview(name = "second")', { { name = 'first' }, { name = 'second' } } },
    { '@Preview(name = "x", showSystemUi = a == b)', { { name = 'x', showSystemUi = 'a == b' } } },
  }

  local PARAMETERS = {
    { '@PreviewParameter(Provider::class) x: String', { { provider = 'q.Provider' } } },
    {
      '@PreviewParameter(provider = Provider::class, limit = 2) x: String',
      { { provider = 'q.Provider', limit = '2' } },
    },
    {
      '@PreviewParameter(limit = 3, provider = q.Provider::class) x: String',
      { { provider = 'q.Provider', limit = '3' } },
    },
    { '@PreviewParameter(Renamed::class) x: String', { { provider = 'q.Other' } } },
    { '@PreviewParameter(Local::class) x: String', { { provider = 'p.Local' } } },
    { '@PreviewParameter(Provider :: class) x: String', { { provider = 'q.Provider' } } },
    {
      'modifier: Modifier = Modifier, @PreviewParameter(Provider::class) x: String',
      { { provider = 'q.Provider' } },
    },
    { '\n    @PreviewParameter(Provider::class)\n    x: String,\n', { { provider = 'q.Provider' } } },
    { 'x: String, content: @Composable () -> Unit = {}', {} },
  }

  it('reads the arguments of a preview', function()
    for _, case in ipairs(PREVIEWS) do
      local source = HEAD .. case[1] .. '\n@Composable\nfun A() {}\n'
      local found = vim.tbl_map(function(preview)
        return preview.params
      end, scanner.scan(source, 'Foo.kt'))

      assert.are.same(case[2], found, source)
    end
  end)

  it('reads a preview written in brackets', function()
    local previews = scanner.scan(HEAD .. '@[Preview(name = "bracket") Composable]\nfun A() {}\n', 'Foo.kt')

    assert.are.same({ { name = 'bracket' } }, { previews[1].params })
  end)

  it('reads the provider of a parameter', function()
    for _, case in ipairs(PARAMETERS) do
      local source = HEAD .. '@Preview\n@Composable\nfun A(' .. case[1] .. ') {}\n'

      assert.are.same(case[2], scanner.scan(source, 'Foo.kt')[1].method_params, source)
    end
  end)
end)

describe('scanner.inspect on what the compiled class is checked against', function()
  it('gives the class the file compiles to', function()
    assert.are.equal('com.example.FooKt', scanner.inspect('package com.example\n', 'Foo.kt').class_name)
    assert.are.equal('FooKt', scanner.inspect('fun a() {}\n', 'foo.kt').class_name)
    assert.are.equal(
      'com.example.Renamed',
      scanner.inspect('@file:JvmName("Renamed")\npackage com.example\n', 'Foo.kt').class_name
    )
  end)

  it('gives the method names of the functions it took for previews', function()
    local source = [[
package com.example

@Preview
@Composable
fun Direct() {}

@ThemePreviews
@Composable
fun Unresolved() {}

@Preview
@Composable
@JvmName("renamed")
fun Renamed() {}

@Composable
fun Plain() {}

fun helper() {}
]]

    assert.are.same({ 'Direct', 'Unresolved', 'renamed' }, scanner.inspect(source, 'Foo.kt').method_names)
  end)
end)
