package rails.macros;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.Type;
import haxe.macro.TypeTools;
import reflaxe.macros.TypingWarnings;
import reflaxe.ruby.naming.RubyNaming;

using StringTools;

/**
	Which Haxe types a client gets back from `render({json: value})`.

	Why: Rails encodes any object, and it does not say when the text is of no
	use. A model gives each of its columns, also `password_digest`. A `Map`, an
	enum, a Haxe `Date` or a class instance gives the fields of the Ruby object
	behind it.

	How: a structure, `String`, a number, `Bool`, `Array`, `haxe.DynamicAccess` and
	`Null` of these keep their names and values, and an enum abstract is its value.
	The encoding of an `extern` Ruby class, such as `ruby.Date`, belongs to Ruby.

	Boundary: nothing is known about a `Dynamic` value or a type parameter. Only
	the strict define reports them.
**/
class JsonValues {
	/** Makes RHX2070 and RHX2071 errors, and refuses `Dynamic`. **/
	public static inline final STRICT_DEFINE = "reflaxe_ruby_strict_json";

	static final PRIVATE_COLUMN = ~/password|digest|encrypted|secret|token/;

	/** Reports a value of `render({json: ...})` that the client cannot use, or that sends a whole record. **/
	public static function check(type:Type, pos:Position):Void {
		var strict = Context.defined(STRICT_DEFINE);
		var found = problem(type, strict);
		if (found != null) {
			report(found, strict, pos);
		}
	}

	/**
		Reports a text such as `render({json: "saved"})`. Rails sends a `String` as
		it is, so the client cannot parse it. Only a text in the code is known here.
	**/
	public static function checkText(payload:Expr):Void {
		switch (payload.expr) {
			case EConst(CString(text, kind)) if (kind != SingleQuotes || !text.contains("$")):
				if (!isJson(text)) {
					report(useless("", "a text that is not JSON. Rails sends it as it is, and the client cannot parse it",
						'Use a structure, such as {message: "..."}, or render({plain: "..."}).'),
						Context.defined(STRICT_DEFINE), payload.pos);
				}
			case _:
		}
	}

	static function isJson(text:String):Bool {
		return try {
			haxe.Json.parse(text);
			true;
		} catch (_:haxe.Exception)
			false;
	}

	static function report(found:String, strict:Bool, pos:Position):Void {
		if (strict) {
			Context.error(found, pos);
		}
		TypingWarnings.warn(found + " Define " + STRICT_DEFINE + " to make this an error.", pos);
	}

	/** What is wrong with `type` as JSON, with its code, or null. `known` also refuses a type that says nothing about the value. **/
	public static function problem(type:Type, known:Bool):Null<String> {
		return visit(type, "", known, []);
	}

	static function visit(type:Type, path:String, known:Bool, seen:Array<String>):Null<String> {
		return switch (type) {
			case TLazy(lazy): visit(lazy(), path, known, seen);
			case TMono(ref): ref.get() == null ? null : visit(ref.get(), path, known, seen);
			case TType(_, _):
				// A structure can contain itself, as in a tree.
				var name = TypeTools.toString(type);
				if (seen.contains(name)) {
					return null;
				}
				seen.push(name);
				visit(TypeTools.follow(type, true), path, known, seen);
			case TAbstract(_.toString() => "haxe.ds.Map", _):
				useless(path, "a Map, and the client gets an object with the Ruby fields of the map", "Use haxe.DynamicAccess, which is an object in JSON.");
			case TAbstract(_.toString() => "haxe.Int64", _):
				useless(path, "an Int64, and the client gets its two halves", "Use a String: Int64.toStr(value).");
			case TAbstract(_.toString() => "rails.action_controller.RenderJson", _): null;
			case TAbstract(ref, params):
				var declaration = ref.get();
				if (ref.toString() == "Null") {
					visit(params[0], path, known, seen);
				} else if (declaration.meta.has(":coreType")) {
					null;
				} else {
					visit(TypeTools.applyTypeParameters(declaration.type, declaration.params, params), path, known, seen);
				}
			case TAnonymous(_.get() => {fields: fields}):
				for (field in fields) {
					var found = visit(field.type, path == "" ? field.name : path + "." + field.name, known, seen);
					if (found != null) {
						return found;
					}
				}
				null;
			case TInst(ref, params): visitClass(ref.get(), params, path, known, seen);
			case TEnum(ref, _):
				useless(path, "the enum " + ref.get().name + ", and the client gets the Ruby fields of its object",
					"Use an enum abstract over String, or a structure.");
			case TFun(_, _): useless(path, "a function, and the client gets an empty object", "Call it, or remove it.");
			// `haxe.DynamicAccess<Int>` is a `Dynamic<Int>`.
			case TDynamic(value) if (value != null): visit(value, path, known, seen);
			case TDynamic(_): known ? useless(path, "Dynamic, and nothing says what the client gets", "Give it a structure type.") : null;
		}
	}

	static function visitClass(owner:ClassType, params:Array<Type>, path:String, known:Bool, seen:Array<String>):Null<String> {
		// The module is the Haxe name: `@:native` changes the name of the class.
		return switch (owner.module) {
			case "String": null;
			case "Array" | "rails.active_record.Relation": visit(params[0], path, known, seen);
			case "Date": useless(path, "a Haxe Date, and the client gets the Ruby fields of its object",
					"Use ruby.Date or TimeWithZone, which are ISO 8601 text in JSON, or a String.");
			case "haxe.io.Bytes": useless(path, "Bytes, and the client gets the Ruby fields of its object", "Use a String: Base64.encode(bytes).");
			case _ if (owner.kind.match(KTypeParameter(_))): known ? useless(path, "a type parameter, and nothing says what the client gets",
					"Declare the parameter of the method as RenderJson. Haxe then checks each call of it.") : null;
			case _ if (encodesItself(owner)): null;
			case _ if (isModel(owner)): record(owner, path);
			case _ if (owner.isExtern): null;
			case _: useless(path, "an instance of " + owner.name + ", and the client gets its Ruby fields, such as open_count for openCount",
					"Use a structure, or give the class a method asJson.");
		}
	}

	public static function isModel(owner:ClassType):Bool {
		return owner.meta.has(":railsModel")
			|| owner.module == "rails.active_record.Base"
			|| (owner.superClass != null && isModel(owner.superClass.t.get()));
	}

	/** True when the class has the method that Rails calls to encode it. **/
	static function encodesItself(owner:ClassType):Bool {
		return Lambda.exists(owner.fields.get(), field -> ["as_json", "serializable_hash"].contains(RubyNaming.toMethodName(field.name)))
			|| (owner.superClass != null && encodesItself(owner.superClass.t.get()));
	}

	static function record(model:ClassType, path:String):String {
		var columns = [
			for (field in model.fields.get())
				if (field.meta.has(":railsColumn")) RubyNaming.toMethodName(field.name)
		];
		// The ones that matter most come first.
		var shown = columns.filter(PRIVATE_COLUMN.match).concat(columns.filter(column -> !PRIVATE_COLUMN.match(column))).slice(0, 3);
		var variable = RecordJson.variableName(model);
		return RailsDiagnosticCodes.tag(RailsDiagnosticCodes.JSON_RECORD)
			+ place(path)
			+ " the model "
			+ model.name
			+ ". Rails sends all its columns"
			+ (shown.length == 0 ? "" : ", such as " + shown.join(", "))
			+ ", and each column that you add later. Put the fields that the client needs in a typedef, and write asJson("
			+ variable
			+ ", "
			+ model.name
			+ "Json) of ControllerDsl.";
	}

	static function useless(path:String, what:String, advice:String):String {
		return RailsDiagnosticCodes.tag(RailsDiagnosticCodes.JSON_VALUE) + place(path) + " " + what + ". " + advice;
	}

	static function place(path:String):String {
		return path == "" ? "The JSON value has" : "The JSON field `" + path + "` has";
	}
}
#end
