package rails.test;

import haxe.macro.Expr;
#if macro
import haxe.macro.Context;
import rails.macros.QueryRefs;
import rails.macros.RailsViewRoots;
import reflaxe.macros.EditorRequest;
import reflaxe.macros.UserCode;
import sys.io.File;
#end

/**
	Typed access to the Rails fixtures of a test.

	`fixture(Todo, "ship")` reads the record `ship` of `test/fixtures/todos.yml`
	(or `spec/fixtures/todos.yml`) and emits `todos(:ship)`. The result is a
	`Todo`. A missing file and a misspelled label are compile errors. In Rails
	they fail when the test runs.

	Rails owns the YAML file and loads it (`fixtures :all` in the test helper).
	When the file has ERB, Rails makes labels at run time, so the label is not
	checked.
**/
class Fixtures {
	public static macro function fixture(model:Expr, ?label:String):Expr {
		var unfinished = label == null ? EditorRequest.unfinishedCall(null, "label:String", [model]) : null;
		if (unfinished != null) {
			return unfinished;
		}
		return UserCode.expand(() -> {
			var type = switch (UserCode.typeExpr(model).expr) {
				case TTypeExpr(TClassDecl(ref)): ref.get();
				case _: Context.error("fixture expects a model class, for example fixture(Todo, \"one\").", model.pos);
			}
			var table = QueryRefs.tableName(type);
			if (table == null) {
				Context.error("fixture cannot find the table of " + type.name + ". Give the class @:railsModel(\"table_name\").", model.pos);
			}
			// Rails reads the fixtures of the table billing_invoices from
			// billing_invoices.yml or billing/invoices.yml. Both give billing_invoices(:label).
			var names = [table].concat([
				for (index in 0...table.length)
					if (table.charAt(index) == "_") table.substr(0, index) + "/" + table.substr(index + 1)
			]);
			var file = RailsViewRoots.projectFile([
				for (root in ["test/fixtures", "spec/fixtures"])
					for (name in names)
						root + "/" + name + ".yml"
			], model.pos);
			if (file == null) {
				Context.error("fixture(" + type.name + ", \"" + label + "\"): there is no test/fixtures/" + table + ".yml or spec/fixtures/" + table
					+ ".yml in the project.",
					model.pos);
			}
			var content = File.getContent(file);
			var labels = fixtureLabels(content);
			if (!labels.contains(label) && content.indexOf("<%") == -1) {
				Context.error("fixture(" + type.name + ", \"" + label + "\"): " + table + ".yml has no such label. It has: " + labels.join(", ") + ".",
					Context.currentPos());
			}
			return macro rails.test.Fixtures.record($model, $v{table}, $v{label});
		});
	}

	/** The checked form that the compiler lowers. Call `fixture`. **/
	public static function record<T>(model:Class<T>, accessor:String, label:String):T {
		throw "rails.test.Fixtures.record must be lowered by reflaxe.ruby.";
	}

	#if macro
	/** The top-level keys of a fixture file. Rails does not load `_fixture` and `DEFAULTS` as records. **/
	static function fixtureLabels(content:String):Array<String> {
		var key = ~/^["']?([^\s"'#:<\-][^"':]*)["']?\s*:(\s|$)/;
		return [
			for (line in content.split("\n"))
				if (key.match(line) && key.matched(1) != "_fixture" && key.matched(1) != "DEFAULTS") key.matched(1)
		];
	}
	#end
}
