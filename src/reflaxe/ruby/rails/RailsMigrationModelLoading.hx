package reflaxe.ruby.rails;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.Type;
import reflaxe.ReflectCompiler;
import reflaxe.macros.TypeNames;

/**
	Finds the classes that `models` and `knownModels` of a `@:railsMigration`
	name, and loads those that the program does not have.

	Why: the names are text, so Haxe does not load the classes for the program.
	The migration compiler reads them after typing. At that point Haxe has given
	each `@:native` class its Ruby name, and a module that extends such a class
	no longer loads: "Module q.A does not define type A".

	What it does: directly after typing, it looks for each name in the program.
	It loads the missing ones in the build macro of a small module that exists
	for this purpose only. Three facts of Haxe 4.3.7 make this necessary:

	- `Context.getType` makes the current module depend on the type. A compile
	  server loads the dependencies of a module with it, so a second compile
	  had the model in the program and wrote a file for it. Nothing depends on
	  the small module, so its dependencies stay out of the next compile.
	- When a callback of `onAfterTyping` adds a type, Haxe calls all of them
	  again, with the new types only. Most programs have all their models, and
	  then nothing is added.
	- Reflaxe keeps the types of the last call. It gets the types of the program
	  back before it generates: the program does not use the added classes, so
	  they have no file in the output.

	A name that does not load stays unknown. The migration compiler reports it.
**/
class RailsMigrationModelLoading {
	static final MODEL_OPTIONS = ["models", "knownModels"];
	static final found = new Map<String, Type>();
	static var missing:Array<String> = [];

	/** Call once for each compile, in an initialization macro. **/
	public static function install():Void {
		var typed = false;
		Context.onAfterTyping(program -> {
			// An editor request compiles no migration.
			if (typed || Context.defined("display")) {
				return;
			}
			typed = true;
			var names = modelNames(program);
			if (names.length > 0) {
				findInProgram(names, program);
				missing = names.filter(name -> !found.exists(name));
			}
			if (missing.length > 0) {
				Context.defineType({
					pack: ["reflaxe", "ruby", "rails"],
					name: "RailsMigrationOnlyModels",
					pos: Context.currentPos(),
					meta: [
						{name: ":build", params: [macro reflaxe.ruby.rails.RailsMigrationModelLoading.loadMissing()], pos: Context.currentPos()}
					],
					kind: TDClass(),
					fields: []
				});
				Context.onGenerate(_ -> @:privateAccess ReflectCompiler.haxeProvidedModuleTypes = program);
			}
		});
	}

	/** The type that a migration names, or null. **/
	public static function find(name:String):Null<Type> {
		return found.get(name) ?? TypeNames.find(name);
	}

	/** The build macro of the small module. **/
	static function loadMissing():Null<Array<Field>> {
		for (name in missing) {
			var type = TypeNames.find(name);
			if (type != null) {
				found.set(name, type);
			}
		}
		return null;
	}

	static function findInProgram(names:Array<String>, program:Array<ModuleType>):Void {
		var simpleNames = [for (name in names) lastPart(name) => true];
		for (type in program) {
			switch (type) {
				case TClassDecl(ref) if (simpleNames.exists(lastPart(ref.toString()))):
					var declared = ref.get();
					for (path in [declared.module + "." + declared.name, declared.module]) {
						if (lastPart(path) == declared.name && names.contains(path)) {
							found.set(path, TInst(ref, []));
						}
					}
				case _:
			}
		}
	}

	static function lastPart(path:String):String {
		return path.substr(path.lastIndexOf(".") + 1);
	}

	static function modelNames(types:Array<ModuleType>):Array<String> {
		var names:Array<String> = [];
		for (type in types) {
			switch (type) {
				case TClassDecl(_.get().meta => meta) if (meta.has(":railsMigration")):
					switch (meta.extract(":railsMigration")) {
						case [{params: [{expr: EObjectDecl(fields)}]}]:
							for (field in fields) {
								if (MODEL_OPTIONS.contains(field.field)) {
									addTexts(field.expr, names);
								}
							}
						case _:
					}
				case _:
			}
		}
		return names;
	}

	static function addTexts(list:Expr, names:Array<String>):Void {
		switch (list.expr) {
			case EArrayDecl(values):
				for (value in values) {
					switch (value.expr) {
						case EConst(CString(name)) if (!names.contains(name)):
							names.push(name);
						case _:
					}
				}
			case _:
		}
	}
}
#end
