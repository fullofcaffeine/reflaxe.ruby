package reflaxe.ruby.rails;

#if (macro || reflaxe_runtime)
import haxe.macro.Expr;
import haxe.macro.Type;
import reflaxe.ruby.naming.RubyNaming;

/**
	The table name of a model: the one place where the compiler, the routes DSL
	and the query macros get it.

	`@:railsModel("categories")` gives the name. The generators always write it,
	because only Rails knows the inflections of the app.

	Without the argument, releases of major 1 add an `s` to the name of an
	emitted model (`categorys`). A database has that table, so the name stays,
	and `ModelDeclarationChecks` warns when Rails would use another one
	(RHX2050). RailsHx writes no `table_name` for an `extern` model, so there the
	name is the one that Rails derives.
**/
class RailsModelTables {
	public static function tableName(model:ClassType):String {
		return explicitName(model) ?? (model.isExtern ? railsName(model.name) : majorOneName(model.name));
	}

	/** The argument of `@:railsModel`, or null. **/
	public static function explicitName(model:ClassType):Null<String> {
		var params = model.meta.extract(":railsModel")[0]?.params ?? [];
		return switch (params[0]?.expr) {
			case EConst(CString(name, _)): name;
			case _: null;
		}
	}

	/** `categories` for `Category`, with the default inflections of Rails. **/
	public static function railsName(className:String):String {
		return RailsInflections.pluralize(RubyNaming.fileName(className));
	}

	/** `categorys` for `Category`. **/
	public static function majorOneName(className:String):String {
		return RubyNaming.fileName(className) + "s";
	}
}
#end
