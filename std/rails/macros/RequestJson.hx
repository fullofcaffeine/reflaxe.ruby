package rails.macros;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.Type;
import haxe.macro.TypeTools;
import reflaxe.macros.EditorRequest;
import reflaxe.macros.UserCode;
import reflaxe.ruby.compiler.RubyTypeSnapshots;

/**
	`jsonBody(OrderRequest)` of `ControllerDsl`: the JSON body of a request as a
	value of a structure type.

	Why: `params[:count]` in Rails can be a number, a text, a list, or missing, and
	the action finds out late. Here the typedef is the shape of the request, and a
	Haxe client can use the same one.

	How: the macro writes the object literal that an author would write, with one
	call of `JsonBody` for each field. A wrong value throws `BadRequest`.

	Boundary: a key that the type does not have is ignored, as `permit` does. The
	values are plain data and have the right types. The rules of the app, such as a
	limit or the owner of a record, stay with the app.
**/
class RequestJson {
	public static function read(type:Null<Expr>):Expr {
		var unfinished = EditorRequest.unfinishedCall(type, "type:Expr", []);
		if (unfinished != null) {
			return unfinished;
		}
		if (EditorRequest.atCursor(type)) {
			return type;
		}
		return UserCode.expand(() -> expand(type));
	}

	static function expand(type:Expr):Expr {
		var written = RecordJson.typePath(type, "jsonBody", "jsonBody(OrderRequest)");
		var target = try Context.typeof(macro(null : $written)) catch (error:haxe.macro.Expr.Error) Context.error(error.message, type.pos);
		var pos = type.pos;
		if (EditorRequest.active()) {
			return macro @:pos(pos) (null : $written);
		}
		// `haxe.DynamicAccess` is an object too, and its inner type is `Dynamic`.
		var isObject = Context.followWithAbstracts(target).match(TAnonymous(_) | TDynamic(_));
		try {
			// Rails wraps arrays and scalars under _json. Both readers keep the declared
			// type on one local for RailsJsonApis, even when there is only one read.
			var read = isObject ? macro @:pos(pos) rails.action_controller.JsonBody.of(this.request) : macro @:pos(pos) rails.action_controller.JsonBody.ofOther(this.request);
			return macro @:pos(pos) {
				final body:rails.action_controller.JsonBody.JsonBodyOf<$written> = $read;
				(${value(macro @:pos(pos) body, target, "", [], pos)} : $written);
			};
		} catch (error:haxe.macro.Expr.Error) {
			// The call keeps its type, so the code that uses the result gives no second error.
			Context.reportError(error.message, error.pos);
			return macro @:pos(pos) (null : $written);
		}
	}

	/** The value that `source`, a `JsonBody`, has as the type `type`. `outer` has the structures around it. **/
	static function value(source:Expr, type:Type, path:String, outer:Array<String>, pos:Position):Expr {
		var name = TypeTools.toString(type);
		return switch (type) {
			case TLazy(lazy): value(source, lazy(), path, outer, pos);
			case TMono(ref) if (ref.get() != null): value(source, ref.get(), path, outer, pos);
			case TAbstract(_.toString() => "Null", [inner]):
				macro @:pos(pos) $source.optional(${reader(inner, path, outer, pos)});
			case TAbstract(_.toString() => "Int", _): macro @:pos(pos) $source.int();
			case TAbstract(_.toString() => "Float", _): macro @:pos(pos) $source.float();
			case TAbstract(_.toString() => "Bool", _): macro @:pos(pos) $source.bool();
			case TInst(_.toString() => "String", _): macro @:pos(pos) $source.string();
			case TInst(_.toString() => "Array", [element]):
				if (isNullable(element)) {
					fail(path + "[]", "can be null, and Rails removes each null from a list", "Use a structure with an optional field for the element.", pos);
				}
				macro @:pos(pos) $source.list(${reader(element, path + "[]", outer, pos)});
			case TAbstract(_.toString() => "haxe.DynamicAccess", [element]):
				macro @:pos(pos) $source.map(${reader(element, path + ".*", outer, pos)});
			case TAbstract(_.get() => declaration, _) if (declaration.meta.has(":enum") && declaration.impl != null):
				// The value itself and not its name, because the type can be private in its module.
				var values = [
					for (constant in RubyTypeSnapshots.classOf(declaration.impl).statics.get())
						if (constant.meta.has(":enum")) Context.storeTypedExpr(UserCode.body(constant))
				];
				macro @:pos(pos) $source.oneOf([$a{values}]);
			case TType(_, _):
				if (outer.contains(name)) {
					fail(path, "contains " + name + " again, and a body has no fixed depth then", "Read the inner part with a type of its own.", pos);
				}
				value(source, TypeTools.follow(type, true), path, outer.concat([name]), pos);
			case TAnonymous(_.get().fields => fields) if (fields.length > 0):
				{
					expr: EObjectDecl([
						for (field in RecordJson.inSourceOrder(fields)) {
							var place = path == "" ? field.name : path + "." + field.name;
							var read = macro @:pos(pos) $source.field($v{field.name});
							var optional = field.meta.has(":optional") && !isNullable(field.type);
							{
								field: field.name,
								expr: optional ? macro @:pos(pos) $read.optional(${
									reader(field.type, place, outer, pos)
								}) : value(read, field.type, place, outer, pos)
							}
						}
					]),
					pos: pos
				};
			case TDynamic(_): fail(path, "is Dynamic, so nothing can check it", "Give it a structure type.", pos);
			case _:
				fail(path, "has the type " + name + ", which JSON does not have",
					"Use a structure, String, a number, Bool, an enum abstract, Array or haxe.DynamicAccess, and convert the value in the action.", pos);
		}
	}

	/** `note -> note.string()`: how to read a value inside another one. `path` gives the name; an element of a list is an `item`. **/
	static function reader(type:Type, path:String, outer:Array<String>, pos:Position):Expr {
		var last = path.split(".").pop();
		var name = ~/^[A-Za-z_]\w*$/.match(last) ? last : "item";
		return {
			expr: EFunction(FArrow, {args: [{name: name}], expr: macro @:pos(pos) return ${value(macro @:pos(pos) $i{name}, type, path, outer, pos)}}),
			pos: pos
		};
	}

	static function isNullable(type:Type):Bool {
		return switch (type) {
			case TLazy(lazy): isNullable(lazy());
			case TMono(ref) if (ref.get() != null): isNullable(ref.get());
			case TAbstract(_.toString() => "Null", _): true;
			case TType(_, _): isNullable(TypeTools.follow(type, true));
			case _: false;
		}
	}

	static function fail<T>(path:String, what:String, advice:String, pos:Position):T {
		var place = path == "" ? "The body" : "The field `" + path + "`";
		return Context.error(RailsDiagnosticCodes.tag(RailsDiagnosticCodes.JSON_BODY) + "jsonBody cannot read this type. " + place + " " + what + ". " +
			advice, pos);
	}
}
#end
