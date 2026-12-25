# RailsHx Typed Cache

## A Part Of A Page

```haxe
<cache key=${board}>
	<h2>${board.title}</h2>
	<partial template=${CardView} locals=${{card: board.cover}} />
</cache>
<cache key=${["summary", I18n.locale]} expiresIn=${10.minutes()}>
	<p>${Texts.boards.summary()}</p>
</cache>
```

```erb
<% cache board do %>
	<h2><%= board.title %></h2>
	<%= render partial: "boards/card", locals: {card: board.cover} %>
<% end %>
<% cache ["summary", I18n.locale], expires_in: 10.minutes() do %>
	<p><%= t("boards.summary") %></p>
<% end %>
```

The key is a model, a relation, a text, a number, a locale, or a list of these. Rails
adds a digest of the template and of the partials that it renders. RailsHx prints the
path of a partial as a literal, so Rails finds each one, and a change of the HHX in one
of them makes a new key.

Two mistakes that show an old page are compile errors:

- `RHX2067`: the key is a model without `updated_at`. Its key would be the same after
  each change.
- `RHX2068`: the part has a translated text, and the key has no locale. Every visitor
  would get the language of the first one. The check reads the content of the tag, and
  not the partials in it.

Rails and RailsHx do not find these:

- A form or a `button_to` in a cached part. It has the CSRF token of the first visitor,
  and the submit of the next one fails.
- Content that depends on the user. Put the user in the key.
- Code in a Ruby class that the template calls. A change there does not change the
  digest, as with a Rails helper.
- A child record that does not touch its parent. Use `@:belongsTo({touch: true})`.

## A Value

```haxe
import rails.Rails;
import rails.cache.CacheKey;

using rails.active_support.Durations;

class BoardStats {
	static inline final openCount:CacheKey<Int> = CacheKey.named("boards/open_count");

	public static function countFor(board:Board):Int {
		return Rails.cache.fetch(openCount.at(board), {expiresIn: 10.minutes(), raceConditionTtl: 5.seconds()}, () -> board.cards.count());
	}
}
```

```ruby
Rails.cache.fetch(["boards/open_count", board], expires_in: 10.minutes(), race_condition_ttl: 5.seconds()) do
  board.cards.count()
end
```

The key has the type of the value, so `read` gives `Null<Int>` and `write` takes an
`Int`. `write`, `read`, `delete` and `exists` have the same names as in Rails
(`exists` is `exist?`).

**Which values.** Rails stores a value with `Marshal`. `CacheKey.named` accepts
`String`, numbers, `Bool`, arrays, maps with `String` or `Int` keys, structures, enums,
and nullable parts of them. `RHX2069` refuses the rest:

- a model: it would come back with the columns that it had when it was stored. Cache
  its id or a structure;
- another class instance: a field that the class got later would be missing;
- a function, and `Dynamic`;
- `Null<T>` as the whole value: `read` could not tell it from no entry.

**An older deploy.** An entry outlives the code that wrote it. The name of a structure
or an enum gets a digest of its fields, for example `"boards/rows:f1482da8"`, so new
code with other fields does not read an old entry. Old and new servers can run at the
same time. Change the name yourself when the meaning changes and the type does not.

In development, Rails caches only after `bin/rails dev:cache`.

## Limits

`render partial:, collection:, cached: true`, `fetch_multi` and counters have no typed
form yet. A `<cache>` in a `<for>` does the work of the first, with one read for each
row. For conditional GET, see `freshWhen` and `stale` in the
[Controller Guide](railshx-controller-guide.md).
