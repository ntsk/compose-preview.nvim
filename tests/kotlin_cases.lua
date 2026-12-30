return {
  { 'fun a() = b!!', { 'a' } },
  { 'fun a() = b as T?', { 'a' } },
  { 'fun a(): Boolean = x > y', { 'a' } },
  { [==[
fun a(): Boolean = x >
    y]==], { 'a' } },
  { [==[
fun a() = x
    ?: y]==], { 'a' } },
  { [==[
fun a() = x ?:
    value]==], { 'a' } },
  { [==[
fun a() = x as
    data]==], { 'a' } },
  { [==[
fun a() = x
    ?.y()
    ?.z]==], { 'a' } },
  { [==[
fun a() = x
    && y
    || z]==], { 'a' } },
  { [==[
fun a() = x in
    y]==], { 'a' } },
  { [==[
fun a() = x is
    String]==], { 'a' } },
  { [==[
fun a() = if (x) 1 else
    2]==], { 'a' } },
  { [==[
fun a(): Int =
    if (flag) 1
    else 2]==], { 'a' } },
  { [==[
fun a() =
    try { 1 } catch (e: Exception) { 2 } finally { }]==], { 'a' } },
  { [==[
fun a() = object : Runnable {
    override fun run() {}
}]==], { 'a' } },
  { [==[
fun a() = "it's // not a comment /* nor this"]==], { 'a' } },
  { [==[
fun a() = '"']==], { 'a' } },
  { [==[
fun a() = '\'']==], { 'a' } },
  { [==[
fun a() = '\u0041']==], { 'a' } },
  { [==[
fun a() { run loop@{ return@loop }; val c = '}' }]==], { 'a' } },
  { [==[
fun a() = "${'}'}${"}"}"]==], { 'a' } },
  { 'fun a() = "cost: $"', { 'a' } },
  { [==[
fun a() = "\$" + "$$" + "${'$'}"]==], { 'a' } },
  { 'fun a() = """ ${"$"}{ """', { 'a' } },
  { 'fun a() = """a"b""c"""', { 'a' } },
  { 'fun a() = """x""""', { 'a' } },
  { 'fun a() = """${ """ } """ }"""', { 'a' } },
  { [==[
fun a() = """
@Preview
@Composable
fun quoted() {}
"""]==], { 'a' } },
  { 'fun a() = "a${ b.map { "${it}" } }c"', { 'a' } },
  { 'fun a() = "http://x/*"', { 'a' } },
  { [==[
fun a() = "x ${
    // it's {
    y /* " ( */
}"]==], { 'a' } },
  { 'fun a() = $$"""{ "pattern": "${", "id": $${id} }"""', { 'a' } },
  { 'fun a() = $$"a ${ b $${name} c"', { 'a' } },
  { '/* " */ fun a() {}', { 'a' } },
  { [==[
/* ' */ fun a() {}]==], { 'a' } },
  { '/* outer /* inner */ fun hidden() { */ fun a() {}', { 'a' } },
  { [==[
// " '
fun a() {}]==], { 'a' } },
  { [==[
/** [a] {@code @Preview fun x() } */
fun a() {}]==], { 'a' } },
  { [==[
// @Preview
// @Composable
// fun hidden() {}
fun a() {}]==], { 'a' } },
  { [==[
val x
    = 1]==], {} },
  { 'val x get() = 1', {} },
  { [==[
val x: Int
    @Composable get() = 1]==], {} },
  { [==[
var x: Int = 0
    get() = field
    set(value) { field = value }]==], {} },
  { [==[
var x = 0
    private set]==], {} },
  { 'val x by lazy { 1 }', {} },
  { [==[
val x by
    lazy { 1 }]==], {} },
  { [==[
val x = first +
    second +
    third]==], {} },
  { [==[
val x: (Int) -> Unit = { value ->
    println(value)
}]==], {} },
  { [==[
val x:
    @Composable () -> Unit = {}]==], {} },
  { [==[
val x: List<
    @Composable () -> Unit
> = emptyList()]==], {} },
  { [==[
val x = source is
    @Suppress("x") String]==], {} },
  { 'val x = other.`as`', {} },
  { 'val x = other.`in`', {} },
  { 'val x = if (wide) { 1 } else { 2 }', {} },
  { 'val x = items.map { it } as List<Int>', {} },
  { [==[
var counter = 0
fun a(): Int = counter++
fun b(): Int = counter--]==], { 'a', 'b' } },
  { 'const val A = 1; const val B = 2', {} },
  { 'val x = 1; fun a() {}', { 'a' } },
  { 'fun a() {} fun b() {}', { 'a', 'b' } },
  { [==[
@all:Marker
val x = 1]==], {} },
  { [==[
@get:Marker
@field:Other
val x = 1]==], {} },
  { 'enum class E { A, B }', {} },
  { [==[
enum class E(val v: Int) {
    A(1),
    B(2);

    fun f() = v
}]==], {} },
  { [==[
interface I {
    fun f()
    @Preview @Composable fun G() {}
}]==], {} },
  { [==[
fun interface I {
    fun run()
}]==], {} },
  { 'data object O', {} },
  { [==[
@JvmInline
value class V(val v: Int)]==], {} },
  { [==[
class A<T>
    where T : Comparable<T>]==], {} },
  { [==[
class A
    : B()]==], {} },
  { [==[
class A(name: String) :
    Parent(name),
    Marker]==], {} },
  { [==[
class A(
    @param:Marker val x: Int,
    private val y: Int,
)]==], {} },
  { 'class A private constructor()', {} },
  { [==[
class A
private constructor()]==], {} },
  { [==[
class A
@Inject internal constructor(private val api: Api) {
    fun load() {}
}]==], {} },
  { [==[
abstract class A {
    abstract fun f()
    companion object {
        const val X = 1
    }
}]==], {} },
  { [==[
sealed class S {
    data class A(val x: Int) : S()
    object B : S()
}]==], {} },
  { [==[
@Themes
@PreviewLightDark
@Preview(name = "Wide", widthDp = WIDE)
annotation class Previews]==], {} },
  { [==[
@Target(AnnotationTarget.FUNCTION)
@Retention(AnnotationRetention.BINARY)
annotation class M]==], {} },
  { 'fun <T> a(x: T): T where T : Any, T : Comparable<T> = x', { 'a' } },
  { 'fun <T : Any> List<Map<String, T>>.a(): T? = null', { 'a' } },
  { 'fun Map<String, List<Int>>?.a() {}', { 'a' } },
  { 'fun (() -> Unit).a() {}', { 'a' } },
  { 'fun @receiver:Suppress("unused") String.a() {}', { 'a' } },
  { 'fun a(vararg x: Int, f: (Int) -> Unit = {}, g: suspend () -> Unit = {}) {}', { 'a' } },
  { 'fun a(x: Int = if (y) { 1 } else { 2 }) {}', { 'a' } },
  { 'fun a(content: @Composable (() -> Unit)? = null) {}', { 'a' } },
  { [==[
fun a(
    x: Int,
    @Marker y: Int,
) {}]==], { 'a' } },
  { 'inline fun <reified T> a(noinline f: () -> T, crossinline g: () -> Unit) {}', { 'a' } },
  {
    [==[
internal suspend inline fun <reified T> Flow<T>.a(crossinline block: (T) -> Unit) {
    collect { block(it) }
}]==],
    { 'a' },
  },
  { 'operator fun Int.plus(o: Int): Int = this', { 'plus' } },
  { 'infix fun Int.`fun`(o: Int): Int = this', { 'fun' } },
  { 'fun `class`() {}', { 'class' } },
  { 'fun `two words`() {}', { 'two words' } },
  { 'fun プレビュー() {}', { 'プレビュー' } },
  { [==[
fun a() {
    val value = 1
    data class L(val x: Int)
    fun inner() {}
}]==], { 'a' } },
  { [==[
fun a() = listOf(
    1,
    2,
)]==], { 'a' } },
  { [==[
fun a() = buildList {
    add(1)
}.map { it }
    .size]==], { 'a' } },
  { [==[
fun a() = x
    .let { value -> value }]==], { 'a' } },
  { [==[
fun a() = when (x) {
    1 -> "one {"
    else -> """ } """
}]==], { 'a' } },
  { [==[
context(scope: Scope)
fun a() {}]==], { 'a' } },
  { 'context(A, B) private fun a() {}', { 'a' } },
  { 'typealias F<T> = (T) -> Unit', {} },
  { [==[
typealias F =
    @Composable (Int) -> Unit]==], {} },
  { 'external fun a(): Int', { 'a' } },
  { 'expect fun a(): Int', { 'a' } },
  { 'actual fun a(): Int = 1', { 'a' } },
  { 'suspend fun a() = coroutineScope { }', { 'a' } },
  { 'tailrec fun a(n: Int): Int = if (n == 0) 0 else a(n - 1)', { 'a' } },
  { [==[
@Suppress("UNUSED")
@OptIn(ExperimentalFoo::class, ExperimentalBar::class)
fun a() {}]==], { 'a' } },
  {
    [==[
@Deprecated("no", ReplaceWith("other()"))
@JvmName("renamed")
public fun String.a(): String = this]==],
    { 'a' },
  },
  { [==[
@Preview(name = "a", widthDp = 100,)
@Composable
fun A() {}]==], { 'A' } },
  { [==[
@Preview(
    name = "multi",
    widthDp = 100,
    heightDp = 200
)
@Composable
fun A() {}]==], { 'A' } },
  { [==[
@Preview (name = "n")
@Composable
fun A() {}]==], { 'A' } },
  { [==[
@androidx.compose.ui.tooling.preview.Preview
@androidx.compose.runtime.Composable
fun A() {}]==], { 'A' } },
  { '@Preview @Composable private fun A() = Box { }', { 'A' } },
  { [==[
@Composable
@Preview
internal fun A(modifier: Modifier = Modifier) {}]==], { 'A' } },
  { [==[
@Preview
@Composable
fun A(
    @PreviewParameter(P::class)
    x: String,
) {}]==], { 'A' } },
  { [==[
@[Preview Composable]
fun A() {}]==], { 'A' } },
  { [==[
@Preview // trailing
@Composable /* inline */ fun A() {}]==], { 'A' } },
  { [==[
@Preview


@Composable

fun A() {}]==], { 'A' } },
  { [==[
@Preview
@Composable
fun A()
{
}]==], { 'A' } },
  { [==[
@Preview
@Composable
fun A(): Unit
    = Box()]==], { 'A' } },
  { [==[
@Preview
@Composable
fun
A() {}]==], { 'A' } },
  {
    [==[
@Preview
@Composable
private fun A() {
    Item(Data.SHORT) {}
}

@Preview
@Composable
private fun B() {}]==],
    { 'A', 'B' },
  },
}
