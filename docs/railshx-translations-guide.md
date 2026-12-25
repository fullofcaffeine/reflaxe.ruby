# RailsHx Typed Translations

The YAML files in `config/locales` stay yours. RailsHx reads their keys and
writes Haxe classes, so the editor completes a key, and a wrong key or a missing
value does not compile. In plain Rails you find these mistakes in the browser.

```yaml
en:
  notes:
    index:
      title: "Todos"
      intro_html: "<b>Welcome</b> %{name}"
      count:
        one: "one note"
        other: "%{count} notes"
```

```bash
bin/rails generate hxruby:translations   # or: bundle exec rake hxruby:gen:translations
```

```haxe
import i18n.Texts;

// In a view
<h1>${Texts.notes.index.title()}</h1>
<p>${Texts.notes.index.introHtml({name: user.name})}</p>
<p>${Texts.notes.index.count({count: notes.length})}</p>
```

```erb
<h1><%= t("notes.index.title") %></h1>
<p><%= t("notes.index.intro_html", name: user.name) %></p>
<p><%= t("notes.index.count", count: notes.length) %></p>
```

Run the command once and commit `src_haxe/i18n/Texts.hx`. From then on
`hxruby:compile` and the other Rake tasks, `hxruby:watch` and `hxruby:dev` update
it when a key changes.

## What The Compiler Checks

| Mistake | Message |
| --- | --- |
| `Texts.note.index.title()` | `Class<i18n.Texts> has no field note (Suggestion: notes)`<!-- error: text-key-missing --> |
| `Texts.notes.index.count()` | `Not enough arguments, expected values:{ count : Int }`<!-- error: text-value-missing --> |
| `introHtml({})` | `Object requires field name`<!-- error: text-value-left-out --> |
| `count({count: 1, nme: "Ada"})` | `{ nme : String, count : Int } has extra field nme`<!-- error: text-value-unknown --> |
| `count({count: "1"})` | `String should be Int`<!-- error: text-value-type --> |
| `title` without `()`, a level such as `Texts.notes` as a value, or values in a variable | `RHX2059` |
| An `_html` text in an attribute | `RHX2066` |

Each message has the position of the mistake. The Rake tasks and the watcher add a
hint, such as ``Did you mean `title`?`` or the other place where the file has the key.

## The Haxe Names

- A level of the file is a field, and a text is a method: `notes.index.title` is
  `Texts.notes.index.title()`.
- `due_on` is `dueOn`. A key that is a Haxe keyword gets a `_` at the end
  (`new_`), and a key that starts with a digit gets one at the start (`_404`). The
  generated Ruby has the name of the file.
- `%{name}` takes a `String` or a number, `%<price>.2f` a `Float`, and `count` of a
  plural an `Int`.
- A key that is `html` or ends with `_html` gives `SafeHtml`, and every other text a
  `String`. A list gives an `Array`, and a number or a Boolean its own type.

The generator reports a key that Rails cannot find: an unquoted `no:` or `yes:`,
which YAML reads as a Boolean, a key with a dot, and a key without a text.

## Escaping

It is the escaping of Rails. A view escapes a plain text. For an `_html` text, Rails
keeps the markup of the file and escapes each value. `SafeHtml` as a value of an
`_html` text stays markup. No code can make `SafeHtml` from a `String`.

`I18n.t` in plain Ruby does **not** escape the values of an `_html` text. So outside a
view, a controller and a mailer, RailsHx emits `ActionController::Base.helpers.t(...)`
for these keys.

## Controllers, Mailers And Other Classes

The call always has the whole key, so it means the same in a partial, in a mailer
and in a namespaced controller, and a text search finds it. Lazy keys (`.title`)
are therefore not used.

| Where | Ruby |
| --- | --- |
| View, instance method of a controller or a mailer | `t("notes.index.title")` |
| Model, job, service, static method | `I18n.t("notes.index.title")` |

## Dates And The Locale

```haxe
import rails.I18n;
import rails.i18n.LocalizeFormat;

I18n.l(note.dueOn, LocalizeFormat.Short);      // l(note.due_on, format: :short)
I18n.l(note.dueOn, Texts.date.formats.day);    // a format of your locale file
I18n.withLocale(Locales.de, () -> mailer.deliverNow());
```

`l` takes a date that is not null, because Rails raises an error for `nil`.
`i18n.Locales` has a constant for each language of the app.

Set the locale in each request:

```haxe
static final lifecycle = {
	aroundAction(useLocale);
};

@:rubyBlockArg
function useLocale(action:() -> Void):Void {
	I18n.withLocale(I18n.availableLocale(params().get("locale")) ?? I18n.defaultLocale, action);
}
```

`withLocale` sets the locale back after the request. With `I18n.locale = ...` in a
`beforeAction`, the next job or request on the same thread would keep it.

`availableLocale` gives null for a name that the app does not have. Rails raises an
error for such a name, so do not pass a value of a request to `Locale.named`.

## A Key That Comes From Data

```haxe
I18n.lookup(Texts.notes.statuses, note.status, "?");
// I18n.t(note.status, scope: "notes.statuses", default: "?")
```

The group is checked and the key is not, so a fallback is required. The group must
have only plain texts without values. The result is a `String`, which a view
escapes. Use a value of your app, such as a status, and not one of a request: a key
with a dot can reach a text below the group, and an empty one is an error.

When the values are an enum, a `switch` that names each text is better, because
Haxe reports a missing case.

## Other Languages

Haxe takes the keys and the values from the default locale. An incomplete
translation never stops a compile. The report shows it:

```bash
bundle exec rake hxruby:translations            # exit status 0
STRICT=1 bundle exec rake hxruby:translations   # fails, for CI
```

It names the texts that a language lacks, plurals without `one` (Rails raises an error
for a count of 1; not reported with `rails-i18n` or the Pluralization backend, which
know the rules of each language), values that the default locale does not have, and
texts that only the other language has.

## Options

| Rake | Rails generator | Meaning |
| --- | --- | --- |
| `LOCALE=de` | `--locale de` | The default locale, when `config.i18n.default_locale` is not a literal in `config/application.rb` or an initializer. |
| `GEMS=devise,rails-i18n` | `--gems ...` | Add the texts of these gems of the bundle. |
| `PATHS=config/locales,app/locales` | `--paths ...` | Directories with locale files, in the order in which Rails loads them. |
| `OUTPUT=`, `PACKAGE=`, `CLASS=` | `--output`, `--package`, `--class-name` | The place and the name of the class. |
| `FORCE=1` | `--force` | Replace a file that was edited or that RailsHx did not write. |

The generated file names its inputs in a comment, so the refresh needs no
configuration. A YAML file with a syntax error gives a warning, and the last good
file stays.

## Limits

- Texts in `.rb` locale files are not known to Haxe.
- Names of models and columns and the messages of validations are texts of Rails. It
  finds them itself in `activerecord`; there is no typed call for them.
- When a language lacks a text, Rails decides what to show. A view shows a
  `translation_missing` element and other code the text `Translation missing: ...`.
  With `config.i18n.fallbacks` both show the default language.

## Why A Generated File

A macro could read the YAML when Haxe compiles. We did not choose it:

- Haxe has no YAML parser, and Ruby has the one that Rails uses.
- The generated classes hold the keys and not the sentences. An edit of a sentence
  changes no Haxe file, so nothing compiles again and Rails reloads the YAML itself.
- Completion, "go to definition", the position of an error and the warm compile
  server work as for any Haxe file. A macro would have to register each YAML file with
  the server and to answer the editor for unfinished code.
- An app without the file pays nothing. With 2,000 texts and 100 calls, the compile
  time was the same as without them, cold (1.7 s) and warm (0.4 to 0.5 s). The refresh
  took 50 ms, and one poll of the watcher 0.1 ms.
- It is the pattern of the route helpers, so there is one thing to learn.

The cost is a file in the repository that must be current. The tasks do that, and
`hxruby:doctor` reports a file that is not.
