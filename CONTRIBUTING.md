# Contributing

Thanks for taking the time to contribute.

## Development setup

```sh
git clone https://github.com/ntsk/compose-preview.nvim
cd compose-preview.nvim
make test
```

The first `make test` clones plenary.nvim and builds a Kotlin treesitter parser
into `.tests/`. Nothing is installed outside the repository.

To try your changes in your own Neovim, point your plugin manager at the working
copy instead of the remote:

```lua
{ dir = vim.fn.expand('~/path/to/compose-preview.nvim'), ft = 'kotlin', opts = {} }
```

## Tests

This project is developed test first. Write a failing test, confirm it fails for
the reason you expect, then make it pass.

```sh
make test                                    # everything
nvim --headless --clean -u tests/minimal_init.lua \
  -c "PlenaryBustedFile tests/scanner_spec.lua"   # one file
```

`PlenaryBustedDirectory` swallows the details when a spec file fails to load, so
run the single-file command when a suite disappears from the output.

The unit tests never touch the network, Gradle, or Java. Anything that does
belongs behind an injected path or option so it stays testable.

```sh
make e2e
```

renders `sample/` for real and checks the output. It needs a JDK 21+, the Android
SDK and the network, which is why it is a separate target. Run it when you change
how Gradle is invoked, how the renderer is called, or the pinned versions.

## Verifying against a real project

`sample/` is a small Compose project used to check the whole pipeline. Open
`sample/app/src/main/java/com/example/sample/Greeting.kt` and run
`:ComposePreview`. Eight cards should render from six `@Preview` declarations.

The sample deliberately exercises the features that are easy to break:

- `@PreviewLightDark`, which must produce visibly different colours because the
  theme reads `isSystemInDarkTheme()`
- several `@Preview` on one function, with `widthDp` changing the layout
- a `@PreviewParameter` provider, which must expand into one card per value
- a `@Preview` without arguments

The other modules cover the ways a project can be laid out. `make e2e` renders
one file from each of them:

- `app/.../TaggedGreeting.kt` uses a composable from `:lib`, so the classes of a
  dependency module have to be built, and a Java class from its own module
- `lib/.../Tag.kt` is a preview inside a library module. `lib/src/test/res`
  redefines the string it reads with one that would crash the preview, which
  checks that test resources are kept out. The module has test fixtures, which
  must not show up as a variant
- `flavored/.../EnvironmentBadge.kt` is a library with product flavors that
  turns its unit tests and instrumented tests off. Its string only exists in
  the flavors, so losing a flavor's resources breaks the build

`app` calls `tasks.whenTaskAdded`, which creates every task as soon as it is
registered. The init script must not look at the task list at that point.

Multipreview annotations are covered by `app/.../Multipreview.kt` and
`lib/.../Tag.kt`. Expanding them relies on `PreviewMethodFinder`, a class inside
the renderer JAR that is not a public API. `java/PreviewFinder.java` is the only
code that touches it, and `make e2e` is what notices when a renderer update
changes it. For `Multipreview.kt` it compares every preview handed to the
renderer, in order, so that a change in any of these shows up:

- nesting, with `ThemePreviews` declared in another module and
  `@PreviewLightDark` coming from a dependency
- every `@Preview` attribute, including a project constant, a float, a colour
  and an `or` of two flags
- identical previews being merged into one
- a plain `@Preview` next to a multipreview on one function, in source order
- a multipreview together with `@PreviewParameter`

When a renderer update changes one of them, decide whether the new behaviour is
acceptable before updating the expectation.

`app/.../OptionalSlot.kt` is a file the Kotlin grammar built by `make deps`
cannot read to the end: after the two parameters typed
`@Composable (() -> Unit)?` it no longer sees any function. Only the first
preview comes from the source, and the rest, a private one, a multipreview and
one with `@PreviewParameter`, have to be read from the compiled classes.
Newer revisions of the grammar parse the file, so the `Makefile` pins the
revision it builds. `make e2e` fails if the parser reads the file to the end,
because the fallback would no longer be exercised: when moving the pin, give the
sample a declaration the new revision cannot read. The parser nvim-treesitter
ships may be one that parses it, so check which parser is on the runtimepath
when a test about this behaves differently for you.

The sample builds with the configuration cache and isolated projects turned on,
because the init script has to work under both.

`sample/` tracks the current Android Gradle Plugin, which means the code paths
for older ones are not exercised by CI. `gradle/compose-preview.init.gradle`
looks for the generated R classes in three places because the directory moved
between AGP versions, and a stale directory left behind by an older AGP is a
recurring source of bugs. Only the first of those three is covered here, so take
care when touching that lookup.

For a library module the R classes and the resource APK come from its unit test
component. The R jar is looked up by its exact path rather than by searching,
because the same directory also collects the output of an ordinary unit test
run, which holds a different R jar.

`make e2e` cannot cover older Android Gradle Plugin versions. When you touch
these lookups, render a project on an older one by hand; 7.4, 8.5 and 8.13 each
lay their output out differently.

## Style

- Lua is formatted with [StyLua](https://github.com/JohnnyMorganz/StyLua) and
  linted with [luacheck](https://github.com/lunarmodules/luacheck). CI runs both.
- Everything in the repository is written in English.
- Comments explain why, not what. Most code here needs none.

```sh
stylua .
luacheck .
```
