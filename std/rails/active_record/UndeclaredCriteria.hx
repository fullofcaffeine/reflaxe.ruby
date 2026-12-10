package rails.active_record;

/**
	The query criteria of a model that declares no `@:railsColumn`, under
	`-D reflaxe_ruby_strict_model_criteria` (RHX2017).

	Without declared columns the compiler cannot check a criteria field, so
	such a model gets `Dynamic` criteria and warning RHX2017 by default: code
	like `Post.where({title: "x"})` compiled in earlier releases and works
	when the column exists in the Rails schema. In strict mode the criteria
	are this type instead. No object converts to it, so `where`, `whereNot`,
	`rewhere`, `findBy`, and `exists` with criteria are compile errors; the
	other relation methods are not affected. Declare the columns that Haxe
	code queries, and the criteria become a typed object of those columns.

	The type has no values and no fields, so it never reaches Ruby. It is an
	abstract over the empty structure only because an abstract needs an
	underlying type; with no `from` conversion, nothing unifies with it.
**/
abstract UndeclaredCriteria({}) {}
