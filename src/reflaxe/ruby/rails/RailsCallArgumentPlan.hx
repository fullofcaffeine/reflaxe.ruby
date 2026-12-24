package reflaxe.ruby.rails;

#if (macro || reflaxe_runtime)
import haxe.macro.Type.ClassType;
import haxe.macro.Type.TypedExpr;
import haxe.macro.TypeTools;
import reflaxe.ruby.naming.RubyNaming;
import reflaxe.ruby.compiler.RubyMetadataLiterals.unwrapTypedExpr as unwrap;

/** One source field retained for a Rails `locals:` object literal. **/
typedef RailsLocalsLiteralField = {
	var rubyName:String;
	var value:TypedExpr;
}

/** One declared field projected from a stable typed `locals:` carrier. **/
typedef RailsLocalsProjectionField = {
	var haxeName:String;
	var rubyName:String;
}

/** One closed `TurboRefreshOptions` field retained for structural keywords. **/
typedef RailsTurboRefreshOptionField = {
	var rubyName:String;
	var value:TypedExpr;
}

/** Closed source-level choice for a Rails response status argument. **/
enum RailsStatusArgumentPlan {
	RailsStatusSymbol(name:String);
	RailsStatusExpression(value:TypedExpr);
}

/** Closed source-level choice for a Rails `locals:` keyword value. **/
enum RailsLocalsArgumentPlan {
	RailsLocalsLiteral(fields:Array<RailsLocalsLiteralField>);
	RailsLocalsProjection(receiver:TypedExpr, fields:Array<RailsLocalsProjectionField>);
}

/**
	Classifies the Rails-specific values shared by two output boundaries.

	Structured `@:rubyKwargs` calls need RubyAST values, while a few validated
	Rails test/Turbo emitters still own target text. Status symbolization and
	`locals:` projection are source-typing decisions, so this service makes them
	once and lets each consumer choose only its representation. It deliberately
	does not mirror general `TypedExpr` structure or encode ordinary Ruby call syntax.

	The nominal host is intentional: Haxe 4.3.7 needs a main type matching this
	module so other modules can import both these helpers and the auxiliary plan
	types. The class is macro-only compiler structure, not emitted Ruby API.
**/
class RailsCallArgumentPlan {
	public static function classifyStatus(expr:TypedExpr):Null<RailsStatusArgumentPlan> {
		var source = unwrap(expr);
		return switch (source.expr) {
			case TConst(TString(value)):
				RailsStatusSymbol(RubyNaming.toLocalName(value));
			case TField(_, FStatic(classRef, fieldRef)) if (isStatusType(classRef.get())):
				RailsStatusSymbol(RubyNaming.toLocalName(fieldRef.get().name));
			case TCall(callee, [value]) if (isNamedStatusCall(callee)):
				switch (unwrap(value).expr) {
					case TConst(TString(literal)): RailsStatusSymbol(RubyNaming.toLocalName(literal));
					case _: RailsStatusExpression(value);
				}
			case TLocal(_) | TField(_, _) if (hasStatusType(expr)):
				// A `Status` held in a local or a field is a runtime String.
				RailsStatusExpression(source);
			case _:
				null;
		}
	}

	/**
		The status plan of a keyword value.

		`source` is the unwrapped value and `typed` is the expression as written.
		`Status.named(value)` is inline, so its `source` is the plain String value
		and only `typed` still has the `Status` type. That String must become a
		Symbol in Ruby: Rails reads a String status through `String#to_i`, so
		`status: "ok"` answers with the HTTP status 0.
	**/
	public static function classifyStatusValue(source:TypedExpr, typed:TypedExpr):Null<RailsStatusArgumentPlan> {
		var plan = classifyStatus(source);
		return plan == null && hasStatusType(typed) ? RailsStatusExpression(source) : plan;
	}

	/**
		True when a call of a method `head` answers a controller request. A class of
		the app can have a `head(path:String)` of its own, and `rails.test.Request`
		has one: their argument is not a status.
	**/
	public static function isStatusCall(access:haxe.macro.Type.FieldAccess, argument:TypedExpr):Bool {
		return switch (access) {
			case FInstance(_.get().pack => pack, _, _) | FStatic(_.get().pack => pack, _): pack.join(".") == "rails.action_controller" || hasStatusType(argument);
			case _:
				true;
		}
	}

	/** True when `expr`, or a wrapper layer around its value, has the type `rails.action_controller.Status`. **/
	static function hasStatusType(expr:TypedExpr):Bool {
		if (isStatusAbstract(expr)) {
			return true;
		}
		return switch (expr.expr) {
			case TParenthesis(inner) | TMeta(_, inner) | TCast(inner, _): hasStatusType(inner);
			case _: false;
		}
	}

	static function isStatusAbstract(expr:TypedExpr):Bool {
		return switch (expr.t) {
			case TAbstract(abstractRef, _): abstractRef.get().name == "Status" && abstractRef.get().pack.join(".") == "rails.action_controller";
			case _: false;
		}
	}

	public static function classifyLocals(expr:TypedExpr):Null<RailsLocalsArgumentPlan> {
		var source = unwrap(expr);
		return switch (source.expr) {
			case TObjectDecl(fields):
				RailsLocalsLiteral([
					for (field in fields)
						{
							rubyName: RubyNaming.toLocalName(field.name),
							value: field.expr
						}
				]);
			case TLocal(_):
				var fields = switch (TypeTools.follow(source.t)) {
					case TAnonymous(anonRef): anonRef.get().fields;
					case _: null;
				}
				if (fields == null || fields.length == 0) {
					null;
				} else {
					RailsLocalsProjection(source, [
						for (field in fields)
							{
								haxeName: field.name,
								rubyName: RubyNaming.toLocalName(field.name)
							}
					]);
				}
			case _:
				null;
		}
	}

	/**
		Retains only the closed refresh option family needed after source typing.

		The options carrier is compiler-erased: accepting only an object literal
		prevents a runtime hash from becoming a hidden raw-attribute escape hatch.
	**/
	public static function classifyTurboRefreshOptions(expr:TypedExpr):Null<Array<RailsTurboRefreshOptionField>> {
		return switch (unwrap(expr).expr) {
			case TObjectDecl(fields):
				var allowed = ["requestId", "method", "scroll"];
				var valid = true;
				for (field in fields) {
					if (!allowed.contains(field.name)) {
						valid = false;
					}
				}
				if (!valid) {
					null;
				} else {
					var byName = [for (field in fields) field.name => field.expr];
					var result:Array<RailsTurboRefreshOptionField> = [];
					for (name in allowed) {
						var value = byName.get(name);
						if (value != null) {
							result.push({rubyName: name == "requestId" ? "request_id" : name, value: value});
						}
					}
					result;
				}
			case TCall(callee, [requestId]) if (isTurboRefreshRequestConversion(callee)):
				[{rubyName: "request_id", value: requestId}];
			case TConst(TNull):
				[];
			case _:
				null;
		}
	}

	static function isTurboRefreshRequestConversion(callee:TypedExpr):Bool {
		return switch (unwrap(callee).expr) {
			case TField(_, FStatic(classRef, fieldRef)): var owner = fullTypeName(classRef.get()); fieldRef.get()
					.name == "fromRequestId" && (owner == "rails.turbo.TurboRefreshOptions_Impl_"
					|| StringTools.endsWith(owner, ".TurboRefreshOptions_Impl_"));
			case _:
				false;
		}
	}

	static function isNamedStatusCall(callee:TypedExpr):Bool {
		return switch (unwrap(callee).expr) {
			case TField(_, FStatic(classRef, fieldRef)): fieldRef.get().name == "named" && isStatusType(classRef.get());
			case _:
				false;
		}
	}

	static function isStatusType(classType:ClassType):Bool {
		var name = fullTypeName(classType);
		// Haxe places an abstract's implementation class in an underscore-prefixed
		// module package. Keep the allowlist Rails-specific: a different library's
		// abstract named Status must not gain Action Controller symbol semantics.
		return name == "rails.action_controller.Status"
			|| name == "rails.action_controller.Status_Impl_"
			|| name == "rails.action_controller._Status.Status_Impl_";
	}

	static function fullTypeName(classType:ClassType):String {
		return (classType.pack.length == 0 ? "" : classType.pack.join(".") + ".") + classType.name;
	}
}
#end
