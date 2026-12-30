local kotlin = require('compose-preview.kotlin')

local function names(source)
  local file = kotlin.read(source)
  return vim.tbl_map(function(declaration)
    return declaration.name
  end, file.functions), file.misread
end

describe('kotlin.read', function()
  it('does not take a literal ${ of a multi-dollar string for a template', function()
    local source = [[
val schema = $$"""{ "pattern": "${", "id": $${id}, "open": "{" }"""
val plain = $$"a ${ b $${name} c"

@Preview
@Composable
fun AfterSchemaPreview() {}
]]
    local found, misread = names(source)

    assert.are.same({ 'AfterSchemaPreview' }, found)
    assert.are.same({}, misread)
  end)

  it('takes a type that continues on the next line for part of its declaration', function()
    local source = [[
val content:
    @Composable () -> Unit = {}

val slots: List<
    @Composable () -> Unit
> = emptyList()

fun build():
    suspend () -> Unit = {}

val checked = source is
    @Suppress("x") String

@Preview
@Composable
fun AfterTypesPreview() {}
]]
    local found, misread = names(source)

    assert.are.same({ 'build', 'AfterTypesPreview' }, found)
    assert.are.same({}, misread)
  end)

  it('takes a body that ends in ++ or -- for the end of its declaration', function()
    local source = [[
var counter = 0

fun next(): Int = counter++

fun previous(): Int = counter--

@Preview
@Composable
fun AfterCounterPreview() {}
]]
    local found, misread = names(source)

    assert.are.same({ 'next', 'previous', 'AfterCounterPreview' }, found)
    assert.are.same({}, misread)
  end)

  it('does not take a name in backticks for a keyword', function()
    local source = [[
val cast = other.`as`
fun afterAs() {}

val member = other.`in`
@Preview
@Composable
fun AfterInPreview() {}
]]
    local file = kotlin.read(source)

    assert.are.same({ 'afterAs', 'AfterInPreview' }, (names(source)))
    assert.are.same(
      { 'Preview', 'Composable' },
      vim.tbl_map(function(annotation)
        return annotation.path
      end, file.functions[2].annotations)
    )
    assert.are.same({}, file.misread)
  end)

  it('reads an annotation with the all use-site target', function()
    local source = [[
@all:Marker
val marked = 1

@Preview
@Composable
fun AfterAllPreview() {}
]]
    local found, misread = names(source)

    assert.are.same({ 'AfterAllPreview' }, found)
    assert.are.same({}, misread)
  end)
end)

describe('kotlin.read on declarations in any order', function()
  local POOL = {
    { '@Preview\n@Composable\nprivate fun %s() {\n    Item(Data.SHORT) {}\n}', true },
    { '@Preview(name = "a, (b) {", widthDp = 1)\n@Composable\nfun %s() = Greeting("x")', true },
    { '@Composable\nfun %s(content: @Composable (() -> Unit)? = null) {}', true },
    { 'fun <T : Comparable<T>> %s(a: List<T>): Map<T, List<T>> where T : Any = emptyMap()', true },
    {
      'internal suspend inline fun <reified T> Flow<T>.%s(crossinline block: (T) -> Unit) {\n    collect { block(it) }\n}',
      true,
    },
    { 'fun %s() =\n    listOf(1, 2)\n        .map { it + 1 }\n        .filter { it > 1 }', true },
    { 'fun %s(): Int =\n    if (flag) 1\n    else 2', true },
    { 'fun %s() = when (x) {\n    1 -> "one {"\n    else -> """ } """\n}', true },
    { 'context(scope: Scope)\nfun %s() {}', true },
    { '@Deprecated("no", ReplaceWith("other()"))\n@JvmName("renamed")\npublic fun String.%s(): String = this', true },
    { 'fun `%s`() { val c = \'}\'; val s = "${ map["}"] } {" }', true },
    { '/** fun commented() { */\nfun %s() {\n    // }\n    /* { */\n}', true },
    { 'expect fun %s(): String', true },
    { 'actual fun %s(): String = "x"', true },
    { 'tailrec fun %s(n: Int): Int = if (n == 0) 0 else %s(n - 1)', true },
    { 'const val %s_WIDTH = 480', false },
    { 'val %sTitle: String\n    get() = "title"', false },
    { 'var %sCount = 0\n    private set', false },
    { 'private val %sLazy by lazy {\n    compute { 1 }\n}', false },
    { 'val %sText = """\n@Preview\n@Composable\nfun quoted() {}\n"""', false },
    { 'typealias %sSlot = @Composable () -> Unit', false },
    { 'typealias %sHandler =\n    suspend (Int) -> Unit', false },
    {
      'data class %sItem(val name: String, val size: Int = 0) {\n    fun nested() {}\n\n    @Preview\n    @Composable\n    fun NestedPreview() {}\n}',
      false,
    },
    { 'class %sRepository\n@Inject internal constructor(private val api: Api) {\n    fun load() {}\n}', false },
    { 'class %sChild(name: String) :\n    Parent(name),\n    Marker', false },
    { 'object %sSamples {\n    val first = "a"\n    fun make() = first\n}', false },
    { 'sealed interface %sState {\n    data object Loading : %sState\n}', false },
    { 'enum class %sMode { Light, Dark; fun other() = Dark }', false },
    { 'fun interface %sAction {\n    fun run()\n}', false },
    { '@Themes\n@PreviewLightDark\n@Preview(name = "Wide", widthDp = WIDE)\nannotation class %sPreviews', false },
    { '@JvmInline\nvalue class %sId(val raw: String)', false },
    { 'val %sChoice = if (wide) { 1 } else { 2 }', false },
    { 'val %sHandler: (Int) -> Unit = { value ->\n    println(value)\n}', false },
    { 'val %sSum = first +\n    second +\n    third', false },
    { 'private val %sRegex = Regex("""\\{(\\w+)\\}""")', false },
    { 'val %sObject = object : Runnable {\n    override fun run() {}\n}', false },
  }

  local function build(seed)
    math.randomseed(seed)
    local parts = { 'package com.example', 'import a.b.C\nimport a.b.D as E' }
    local expected = {}

    for position = 1, math.random(2, 9) do
      local entry = POOL[math.random(#POOL)]
      local name = ('N%d'):format(position)
      table.insert(parts, (entry[1]:gsub('%%s', name)))
      if entry[2] then
        table.insert(expected, name)
      end
    end

    return table.concat(parts, math.random(2) == 1 and '\n\n' or '\n'), expected
  end

  it('finds the top-level functions and reports nothing unread', function()
    for seed = 1, 400 do
      local source, expected = build(seed)
      local found, misread = names(source)

      assert.are.same(expected, found, ('seed %d:\n%s'):format(seed, source))
      assert.are.same({}, misread, ('seed %d:\n%s'):format(seed, source))
    end
  end)
end)

describe('kotlin.read on one declaration after another', function()
  local CASES = dofile('tests/kotlin_cases.lua')
  local HEAD = 'package com.example\n\n'
  local TAIL = '\n\n@Preview\n@Composable\nfun Tail() {}\n'

  local REWRITES = {
    {
      'as written',
      function(source)
        return source
      end,
    },
    {
      'with Windows line endings',
      function(source)
        return (source:gsub('\n', '\r\n'))
      end,
    },
    {
      'with a line comment after every line',
      function(source)
        return (source:gsub('\n', ' // { ( " \' @Preview fun\n'))
      end,
    },
    {
      'with a block comment before every line',
      function(source)
        return (source:gsub('\n', '\n/* } ) " \' // */ '))
      end,
    },
    {
      'with spaces and tabs after every line',
      function(source)
        return (source:gsub('\n', ' \t\n'))
      end,
    },
    {
      'with a byte order mark and no final newline',
      function(source)
        return '\239\187\191' .. (source:gsub('%s+$', ''))
      end,
    },
  }

  local function check(source, expected, label)
    local file = kotlin.read(source)
    local found = vim.tbl_map(function(declaration)
      return declaration.name
    end, file.functions)

    assert.are.same(expected, found, label)
    assert.are.same({}, file.misread, label)
    assert.are.equal('com.example', file.package, label)
    assert.are.same(
      { 'Preview', 'Composable' },
      vim.tbl_map(function(annotation)
        return annotation.path
      end, file.functions[#file.functions].annotations),
      label
    )
  end

  for _, rewrite in ipairs(REWRITES) do
    it('finds the functions ' .. rewrite[1], function()
      for number, case in ipairs(CASES) do
        local source = rewrite[2](HEAD .. case[1] .. TAIL)
        local expected = vim.list_extend(vim.deepcopy(case[2]), { 'Tail' })

        check(source, expected, ('case %d:\n%s'):format(number, source))
      end
    end)
  end

  it('finds the functions of every pair of declarations', function()
    for first, before in ipairs(CASES) do
      for second, after in ipairs(CASES) do
        local source = HEAD .. before[1] .. '\n' .. after[1] .. TAIL
        local expected = vim.list_extend(vim.list_extend(vim.deepcopy(before[2]), after[2]), { 'Tail' })

        check(source, expected, ('cases %d and %d:\n%s'):format(first, second, source))
      end
    end
  end)
end)
