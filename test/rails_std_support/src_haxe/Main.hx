import services.InventoryReport;
import services.StockUnits;

// Regression fixture for Haxe std types in Rails output.
//
// Rails mode used to drop every compiled std type while the generated Ruby
// still named them, so this program compiled and then failed with
// `uninitialized constant Haxe`. Now the compiler writes the std types that
// the output refers to under `app/lib/railshx/runtime/haxe_std` and loads them
// from `config/initializers/railshx_haxe_std.rb`.
//
// `npm run test:rails-std-support` runs this output and compares it with the
// Haxe interpreter (`expected.stdout`). The `rails_std_support` snapshot shows
// the emitted file set. Both lanes add `--macro include("views")`, because a
// template class is an ERB artifact and has no Ruby constant to refer to here
// (`invalid_src/InvalidTemplateValueMain.hx` proves the warning and the error).
//
// `StockUnits` has only static inline functions. Rails mode drops such a class
// when every call is inlined, but `StockUnits.fromDozens` is used as a function
// value below, so the class must be emitted for `Services::StockUnits` to exist.
class Main {
	static function main():Void {
		var json = InventoryReport.summarize([4, 12, 7]);
		Sys.println(json);
		Sys.println(InventoryReport.totalFromJson(json));
		Sys.println(InventoryReport.stockByName([" bolt", "nut ", "bolt"]));
		Sys.println(InventoryReport.describe(InventoryReport.firstLarge([4, 12, 7], 10)));
		Sys.println(InventoryReport.describe(InventoryReport.firstLarge([4, 7], 10)));
		Sys.println(InventoryReport.average([4, 12, 7]));
		Sys.println(Math.isNaN(InventoryReport.rootOfNegative()));
		Sys.println(InventoryReport.countedYear());
		Sys.println(InventoryReport.isCount(4) + " " + InventoryReport.isCount("bolt"));
		var toUnits = StockUnits.fromDozens;
		Sys.println(toUnits(3));
	}
}
