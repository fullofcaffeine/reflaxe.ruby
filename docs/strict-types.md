# Strict Types For App Code

Haxe has ways around its own type checker: `Dynamic`, `Any`, an unchecked
`cast`, `untyped`, and `Reflect`. The compiler finds no mistake in code that
uses them. That matters most when a coding agent writes the code, because an
agent often uses one of them to make a compile error go away.

`-D reflaxe_ruby_strict_types` makes each of them a compile error (`RHX2048`) in
the source of your app. It is off by default. Add the line to `build.hxml` and
to `build-client.hxml`:

```hxml
-D reflaxe_ruby_strict_types
```

One compile reports every place, at its position in your source:

<!-- error: strict-types-dynamic -->
```haxe
// Rejected
var guest:Dynamic = User.findBy({email: "guest@example.test"});
```

The compiler prints:

<!-- error: strict-types-dynamic -->
```text
controllers/SessionsController.hx:12: characters 7-12 : [RHX2048] guest has the type Dynamic. Use a precise type: a typedef, an enum, a type parameter, or a typed extern. To allow this one place, write @:rubyAllowUntyped("reason") before it.
```

The todoapp compiles with the define, for the server, for the browser client and
for the Playwright specs. The app that `hxruby:install` and the generators write
compiles with it too.

## What Is An Error, And What To Use

| In app code | Use this |
| --- | --- |
| A variable, argument, result, field, type parameter, typedef, enum value or abstract with the type `Dynamic` or `Any`, also inside another type (`Array<Dynamic>`) | A typedef, an enum, a type parameter, or a typed extern |
| A value that is only inferred as `Dynamic`, such as `var row = Library.load()` | A typed extern for the library, or one function that checks the value and returns a precise type |
| `cast value` | `cast(value, Type)` or `Std.downcast(value, Type)`, which check the class |
| `untyped expression` | A typed extern for the API |
| `Reflect.field`, `setField`, `getProperty`, `setProperty`, `callMethod`, `hasField`, `deleteField`, `fields`, `makeVarArgs` | A typedef with the fields, `haxe.DynamicAccess<T>`, or a `Map` |
| `js.Syntax.code`, `js.Syntax.plainCode` | A typed extern. `js.html` has most of the browser API |
| `catch (error:Dynamic)` | `catch (error:haxe.Exception)`, or the class of the error |

You can still pass a typed value to a library function that takes `Dynamic`, and
use the `Reflect` functions that do not read a name, such as `Reflect.compare`.

The deprecated conversions of `TurboFetchOptions`, `TurboFetchResponse` and
`TurboRequestBody` do not exist with the define. See the
[Turbo guide](railshx-turbo-guide.md#form-and-fetch-hooks).

The options of `click`, `getByText` and `getByLabel` in `rails.test.playwright`
have the type `Dynamic` without the define, as in earlier releases. With it they
are `ClickOptions` and `GetByTextOptions`, so a wrong option name is an error.

## Allow One Place

Some data has no type that Haxe can check. Write `@:rubyAllowUntyped` with a
reason directly before the expression, the variable, the field, or the type:

```haxe
var settings:Settings = @:rubyAllowUntyped("The JSON column holds only what Settings.write stored.") haxe.Json.parse(text);
```

The marker without a reason is an error and allows nothing. It does not work on
a whole class. On a declaration it also covers the uses of the declared value,
and on an abstract its methods. So a search for `@:rubyAllowUntyped` shows every
exception in the app. Prefer a small function or abstract that gives the rest of
the app a precise type.

## Whose Code It Checks

The check covers files below the directory where the compile starts. It does not
cover:

- RailsHx, RubyHx and the Haxe standard library;
- a directory with a `haxelib.json` file, and directories named `vendor`,
  `node_modules` or `.haxelib`;
- code that a macro generated, also when it has a position in your file.

## What It Cannot See

The check reads the typed program after the ordinary type check. It does not
report:

- code that the compile does not reach, such as a module that nothing imports;
- a class path outside the directory where the compile starts;
- the source of your own macros;
- a library type that hides an unchecked value, such as
  `haxe.extern.EitherType` or an abstract over `Dynamic`;
- `using Reflect` calls that Haxe inlines, and `Type.createInstance`;
- a `Dynamic` result that the code does not use;
- the arguments of a method that overrides a library method with `Dynamic`
  arguments. A use of their fields is reported.

It also trusts what an extern says. An extern with a wrong type is as unsafe as
a `cast`.

A position can be wrong inside an interpolated string that has an emoji before
the expression. The line is correct.

`-D reflaxe_ruby_strict` is a different rule: it rejects raw Ruby
(`untyped __ruby__(...)`). See
[Getting Started](getting-started.md).

## Cost

Without the define the compiler does not load the check. With it, the todoapp
server compile takes about 0.2 seconds longer (of 3.5 seconds), and the browser
client compile about 0.05 seconds.

## Adopt It In An Existing App

Set the define on one compile and read the list. Fix the declarations first: a
precise type on one function often removes several reports of its uses. The Ruby
adoption generators write `Dynamic` where they cannot infer a type, and the check
reports those places too. A comment before each one names the arguments and the
result without a type, and the Ruby method to read. The generators do not write
`@:rubyAllowUntyped` there: only the person who reads the method knows whether a
precise type exists.
