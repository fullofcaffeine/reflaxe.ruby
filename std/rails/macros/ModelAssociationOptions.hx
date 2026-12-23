package rails.macros;

#if macro
import haxe.macro.Expr;
import reflaxe.macros.UserCode;

/**
	Checks the association options `counterCache`, `touch`, `primaryKey`,
	`polymorphic`, and `as` in the source of one model.

	Why: Rails accepts a wrong value in most of these options when the class
	loads and fails, or does nothing, when the association is used. Each check
	here stops at the option of the user.

	What: the shape of the value, the association kinds that Rails accepts the
	option on, and the options that cannot stand together. These need only the
	model that is being built.

	Boundary: the names that point at a column or an association of another
	model are checked by `reflaxe.ruby.rails.RailsAssociationColumns` when the
	compiler emits the model, because two models that name each other are built
	one inside the other. `ModelMacro` checks the foreign-key columns.
**/
class ModelAssociationOptions {
	/** The options that this module owns, in the order that messages list them. **/
	public static final names = ["counterCache", "touch", "primaryKey", "polymorphic", "as"];

	static final kindsByOption = [
		"counterCache" => [":belongsTo", ":hasMany"],
		"touch" => [":belongsTo", ":hasOne"],
		"primaryKey" => [":belongsTo", ":hasMany", ":hasOne"],
		"polymorphic" => [":belongsTo"],
		"as" => [":hasMany", ":hasOne"]
	];

	/** Checks one option of `names`; `kind` is the association metadata, for example `:hasMany`. **/
	public static function validate(kind:String, option:ObjectField):Void {
		var kinds = kindsByOption.get(option.field);
		if (kinds.indexOf(kind) < 0) {
			UserCode.fail("@:association option " + option.field + " is not valid for @" + kind + ". Rails supports it on "
				+ [for (name in kinds) "@" + name].join(" and ") + ".",
				option.expr.pos);
		}
		var accepted = switch (option.field) {
			case "counterCache" | "touch": isTrue(option.expr) || isName(option.expr) ? null : "must be true or the name of a column, written as a String literal";
			case "polymorphic": isTrue(option.expr) ? null : "must be the literal true. Remove it from an association with one target model";
			case _: isName(option.expr) ? null : "must be a non-empty String literal";
		}
		if (accepted != null) {
			UserCode.fail("@:association option " + option.field + " " + accepted + ".", option.expr.pos);
		}
	}

	/** Rejects options that have no meaning next to `through` or `polymorphic`. **/
	public static function validateTogether(options:Array<ObjectField>):Void {
		var has = [for (option in options) option.field => true];
		for (option in options) {
			if (has.exists("through") && names.indexOf(option.field) >= 0) {
				UserCode.fail("@:association option "
					+ option.field
					+ " has no effect together with through. Declare it on the association that through names.",
					option.expr.pos);
			}
			if (has.exists("polymorphic")) {
				var advice = switch (option.field) {
					case "className":
						"The class of each row is in its type column.";
					case "inverseOf":
						"Declare inverseOf on the @:hasMany or @:hasOne side, next to `as`.";
					case "primaryKey":
						"RailsHx supports a polymorphic association only over the primary key of each target model.";
					case _:
						null;
				}
				if (advice != null) {
					UserCode.fail("@:association option " + option.field + " cannot stand together with polymorphic. " + advice, option.expr.pos);
				}
			}
			if (has.exists("as") && option.field == "primaryKey") {
				UserCode.fail("@:association option primaryKey cannot stand together with as. RailsHx supports a polymorphic association only over the primary key of each target model.",
					option.expr.pos);
			}
		}
	}

	static function isTrue(expr:Expr):Bool {
		return expr.expr.match(EConst(CIdent("true")));
	}

	static function isName(expr:Expr):Bool {
		return switch (expr.expr) {
			case EConst(CString(value, _)): value != "";
			case _: false;
		}
	}
}
#end
