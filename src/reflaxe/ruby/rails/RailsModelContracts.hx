package reflaxe.ruby.rails;

#if (macro || reflaxe_runtime)
import haxe.Json;
import haxe.macro.Type;
import reflaxe.ruby.compiler.RubyTypeSnapshots;
import reflaxe.ruby.naming.RubyNaming;

/**
	The list of what Haxe believes about each Rails-owned model.

	Why: an `extern` `@:railsModel` class describes a model that Ruby owns, and
	Haxe cannot read that Ruby. When somebody renames an association or drops a
	column there, the Haxe code still compiles and fails in Rails.

	What: `.railshx/models.haxe.json` has the table, the columns and the
	associations of each such model, with their Ruby names. The task
	`hxruby:models` compares it with the running app
	(`lib/hxruby/model_contracts.rb`). An app without such a model gets no file.

	Boundary: an option is in the list only when the contract names it. The task
	asks Rails for the rest, which knows concerns and gems.
**/
class RailsModelContracts {
	public static inline final PATH = ".railshx/models.haxe.json";
	public static inline final KIND = "model_contracts";

	static final MACROS = [
		":belongsTo" => "belongs_to",
		":hasMany" => "has_many",
		":hasOne" => "has_one",
		":hasOneAttached" => "has_one_attached",
		":hasManyAttached" => "has_many_attached"
	];

	/** The options that hold a Ruby name. **/
	static final NAME_OPTIONS = ["foreignKey", "primaryKey", "as", "through"];

	static var types:Array<ModuleType> = [];

	/** The types of this build. The compiler does not compile an `extern` class, so it never comes to one by itself. **/
	public static function useTypes(moduleTypes:Array<ModuleType>):Void {
		types = moduleTypes;
	}

	/** The text of the list, or null when the build has no Rails-owned model. `constantOf` gives the Ruby name of a class. **/
	public static function render(constantOf:ClassType->String):Null<String> {
		var models:Array<{name:String, text:String}> = [];
		for (type in types) {
			switch (type) {
				case TClassDecl(RubyTypeSnapshots.classOf(_) => model) if (model.isExtern && model.meta.has(":railsModel")):
					var name = model.pack.concat([model.name]).join(".");
					models.push({name: name, text: modelText(name, model, constantOf)});
				case _:
			}
		}
		types = [];
		if (models.length == 0) {
			return null;
		}
		models.sort((left, right) -> Reflect.compare(left.name, right.name));
		return '{\n  "version": 1,\n  "models": [\n' + models.map(model -> model.text).join(",\n") + "\n  ]\n}\n";
	}

	static function modelText(name:String, model:ClassType, constantOf:ClassType->String):String {
		var columns:Array<String> = [];
		var associations:Array<String> = [];
		for (field in model.fields.get()) {
			if (field.meta.has(":railsColumn")) {
				columns.push(object([
					text("name", RubyNaming.toMethodName(field.name)),
					"\"nullable\": " + isNullable(field.type)
				]));
			}
			for (entry in field.meta.get()) {
				if (MACROS.exists(entry.name)) {
					associations.push(association(field, entry.name, constantOf));
				}
			}
		}
		return "    {\n" + [
			text("haxe", name),
			text("ruby", constantOf(model)),
			text("table", RailsModelTables.tableName(model)),
			list("columns", columns),
			list("associations", associations)
		].map(line -> "      " + line).join(",\n") + "\n    }";
	}

	static function association(field:ClassField, meta:String, constantOf:ClassType->String):String {
		var parts = [text("name", RubyNaming.toMethodName(field.name)), text("macro", MACROS[meta])];
		if (StringTools.endsWith(meta, "Attached")) {
			return object(parts);
		}
		parts.push("\"nullable\": " + isNullable(field.type));
		if (RailsAssociationColumns.isPolymorphic(field)) {
			parts.push("\"polymorphic\": true");
		} else {
			var target = RailsAssociationValidator.targetModel(field.type);
			if (target != null) {
				parts.push(text("class", constantOf(target)));
			}
		}
		var entry = RailsAssociationValidator.associationEntry(field);
		for (option in NAME_OPTIONS) {
			var value = RailsAssociationValidator.stringOption(entry, option);
			if (value != null) {
				parts.push(text(RubyNaming.toMethodName(option), RubyNaming.toMethodName(value.value)));
			}
		}
		return object(parts);
	}

	static function isNullable(type:Type):Bool {
		return switch (type) {
			case TAbstract(_.toString() => "Null", _): true;
			case TLazy(lazy): isNullable(lazy());
			case TType(ref, params): isNullable(haxe.macro.TypeTools.applyTypeParameters(ref.get().type, ref.get().params, params));
			case _: false;
		}
	}

	static function text(key:String, value:String):String {
		return Json.stringify(key) + ": " + Json.stringify(value);
	}

	static function object(parts:Array<String>):String {
		return "{ " + parts.join(", ") + " }";
	}

	static function list(key:String, items:Array<String>):String {
		return Json.stringify(key) + ": [" + (items.length == 0 ? "]" : "\n        " + items.join(",\n        ") + "\n      ]");
	}
}
#end
