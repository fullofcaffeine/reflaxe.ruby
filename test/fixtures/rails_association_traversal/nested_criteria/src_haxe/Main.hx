// Importing `catalog.Item` first is deliberate: `Item`'s build macro checks its
// `@:belongsTo` target, which builds `accounts.Owner` while `Item` is still
// being built. `Owner` then reads the columns of `Item` for its nested
// association criteria from `catalog/Item.hx`, the path that RHX2016 covers.
import catalog.Item;
import family.Child;
import family.Household;
import reports.OwnerQueries;

// Fixture: typed nested association criteria (`where({items: {...}})`).
//
// Demonstrates: a column of the associated model keeps its declared type in
// the nested criteria, also when that model is still being built and its
// columns are read from source. `ItemKind` is an enum abstract of the same
// package, so `{items: {kind: ItemKind.Box}}` type-checks and
// `{items: {kind: "box"}}` does not.
// Earlier releases widened such a column to `Dynamic` on this path.
// `family.Child` has a private enum abstract column: `family.Parent` reads it
// from source (the two models name each other) and `family.Household` from the
// built class (`Child` is used first and does not name `Household`).
// Negative fixtures: `invalid_value` (a String for the enum column),
// `invalid_private_value_source` and `invalid_private_value_built` (a String
// for the private column, on each path), and `unresolved_type` (a column type
// that only an `import.hx` names: warning RHX2016, an error with
// -D reflaxe_ruby_strict_model_column_types), run by
// `scripts/ci/rails-association-traversal-smoke.js`.
class Main {
	static function main() {
		var item:Item = null;
		Sys.println(item == null);
		Sys.println(OwnerQueries.boxOwners != null);
		var child:Child = null;
		Sys.println(child == null);
		Sys.println(Child.topParentCount != null);
		var household:Household = null;
		Sys.println(household == null);
	}
}
