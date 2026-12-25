package rails.macros;

#if (macro || reflaxe_runtime)
import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.Type;
import reflaxe.macros.TypingWarnings;
import reflaxe.macros.UserCode;
import reflaxe.ruby.naming.RubyNameSuggestions;
import reflaxe.ruby.naming.RubyNaming;

/**
	`@:acceptsNestedAttributes({...})` on an association of a model, the typed
	form of `accepts_nested_attributes_for`.

	Why: a form can save a record together with the records of an association.
	Rails reads their values from `cards_attributes`, and only when the model
	accepts them. The metadata is on the association field, so its name cannot be
	wrong.

	What: `validate` checks the options in the build macro of the model, `lines`
	writes the Ruby, and `checkUse` finds a permit list or test params that name
	nested attributes the model does not accept.

	Boundary: the class can also accept them in Ruby code that Haxe does not see.
	So `checkUse` gives a warning (RHX2056), and none for a Rails-owned model or
	for a model with Ruby code in its class body.
**/
class NestedAttributes {
	public static inline final META = ":acceptsNestedAttributes";

	/** Makes RHX2056 an error. **/
	static inline final STRICT_DEFINE = "reflaxe_ruby_strict_nested_attributes";

	static final OPTIONS = ["allowDestroy", "rejectIf", "limit", "updateOnly"];

	/** Metadata that runs Ruby code in the class body of the model. **/
	static final RUBY_CODE = [":rubyInclude", ":rubyPrepend", ":rubyExtend", ":railsClassMacro"];

	#if macro
	/** Checks the metadata of one model field. `kind` is `:hasMany`, `:hasOne`, `:belongsTo`, or the empty string. **/
	public static function validate(field:Field, meta:MetadataEntry, kind:String, polymorphic:Bool):Void {
		if (kind == "") {
			UserCode.fail("@:acceptsNestedAttributes belongs on an association. Put it on a @:hasMany, @:hasOne or @:belongsTo field of this model.", meta.pos);
		}
		if (polymorphic) {
			UserCode.fail('@:acceptsNestedAttributes cannot stand on the polymorphic association '
				+ field.name
				+ ": Rails does not know which class to build.",
				meta.pos);
		}
		var options = switch (meta.params) {
			case null | []: [];
			case [{expr: EObjectDecl(options)}]: options;
			case params:
				UserCode.fail("@:acceptsNestedAttributes expects one options object, for example @:acceptsNestedAttributes({allowDestroy: true}).",
					params[0].pos);
		}
		for (option in options) {
			var problem = switch [option.field, option.expr.expr] {
				case ["allowDestroy" | "updateOnly", EConst(CIdent("true" | "false"))]: option.field == "updateOnly" && kind == ":hasMany" ? "has no effect on @:hasMany. Rails finds the record of a list by its id. Remove it" : null;
				case ["allowDestroy" | "updateOnly", _]: "must be true or false";
				case ["rejectIf", EConst(CString("allBlank", _))]: null;
				case ["rejectIf", _]: 'must be "allBlank", which ignores a record whose values are all empty';
				case ["limit", EConst(CInt(value, _))] if (Std.parseInt(value) > 0):
					kind == ":hasMany" ? null : "has no effect on an association with one record. Remove it";
				case ["limit", _]: "must be a positive Int literal";
				case _: "is unknown." + RubyNameSuggestions.hint(option.field, OPTIONS) + " Supported options: " + OPTIONS.join(", ");
			}
			if (problem != null) {
				UserCode.fail("@:acceptsNestedAttributes option " + option.field + " " + problem + ".", option.expr.pos);
			}
		}
	}

	/**
		Warns when `key` names the nested attributes of an association that does
		not accept them, or `_destroy` when the association does not allow it. Rails
		then drops the values, or raises for the unknown attribute. Code that runs
		after typing gives its own `warn`.
	**/
	public static function checkUse(model:Null<ClassType>, key:String, attributes:Array<{final name:String; final pos:Position;}>, pos:Position,
			?warn:(text:String, pos:Position) -> Void):Void {
		if (model == null || model.isExtern || Lambda.exists(RUBY_CODE, model.meta.has)) {
			return;
		}
		var association = Lambda.find(model.fields.get(),
			field -> QueryRefs.associationModel(field) != null
				&& RubyNaming.toMethodName(field.name + "Attributes") == RubyNaming.toMethodName(key));
		if (association == null) {
			return;
		}
		var name = association.name;
		var accepts = association.meta.extract(META)[0];
		var destroy = Lambda.find(attributes, attribute -> attribute.name == "_destroy");
		var problem = if (accepts == null) {
			{
				text: model.name + '.$name does not accept nested attributes, so Rails cannot save $key. Add @:acceptsNestedAttributes to $name.',
				pos: pos
			};
		} else if (destroy != null && !allowsDestroy(accepts)) {
			{
				text: 'Rails ignores _destroy for ' + model.name + '.$name. Write @:acceptsNestedAttributes({allowDestroy: true}) on $name.',
				pos: destroy.pos
			};
		} else {
			return;
		}
		var message = RailsDiagnosticCodes.tag(RailsDiagnosticCodes.MODEL_NESTED_ATTRIBUTES) + problem.text;
		if (Context.defined(STRICT_DEFINE)) {
			Context.error(message, problem.pos);
		}
		(warn ?? TypingWarnings.warn)(message + " Define " + STRICT_DEFINE + " to make this an error.", problem.pos);
	}

	static function allowsDestroy(meta:MetadataEntry):Bool {
		return switch (meta.params) {
			case [{expr: EObjectDecl(options)}]:
				Lambda.exists(options, option -> option.field == "allowDestroy" && option.expr.expr.match(EConst(CIdent("true"))));
			case _: false;
		}
	}
	#end

	/** `accepts_nested_attributes_for :cards, allow_destroy: true` for each association with the metadata. **/
	public static function lines(fields:Array<ClassField>):Array<String> {
		return [
			for (field in fields)
				if (field.meta.has(META)) {
					var options = switch (field.meta.extract(META)[0].params) {
						case [{expr: EObjectDecl(options)}]: options;
						case _: [];
					}
					"accepts_nested_attributes_for :" + RubyNaming.toMethodName(field.name) + [
						for (option in options)
							", " + RubyNaming.toMethodName(option.field) + ": " + switch (option.expr.expr) {
								case EConst(CString(value, _)): ":" + RubyNaming.toMethodName(value);
								case EConst(CIdent(value) | CInt(value, _)): value;
								case _: "nil";
							}
					].join("");
				}
		];
	}
}
#end
