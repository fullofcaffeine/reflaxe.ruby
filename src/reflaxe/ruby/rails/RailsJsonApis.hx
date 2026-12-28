package reflaxe.ruby.rails;

#if (macro || reflaxe_runtime)
import haxe.macro.Context;
import haxe.macro.Expr.Position;
import haxe.macro.Type;
import haxe.macro.TypeTools;
import haxe.macro.TypedExprTools;
import rails.macros.JsonApiMacro;
import rails.macros.JsonValues;
import rails.macros.RailsDiagnosticCodes;
import reflaxe.data.ClassFuncData;
import reflaxe.ruby.compiler.RubyMetadataLiterals.fieldAccessRawName;
import reflaxe.ruby.compiler.RubyMetadataLiterals.metadataStringLiteral;
import reflaxe.ruby.compiler.RubyMetadataLiterals.unwrapTypedExpr;
import reflaxe.ruby.naming.RubyNaming;

/** One route: the HTTP methods and the path of an action. **/
typedef RailsActionRoute = {
	final verbs:Array<String>;
	final path:String;
}

/** One function of a `JsonApi`. **/
private typedef JsonCall = {
	final name:String;
	final method:String;
	final path:String;
	final result:Type;
	final body:Null<Type>;
	final pos:Position;
}

/**
	Compares the functions of each `rails.routing.JsonApi` with the server.

	Why: the browser and the server are two builds. A function that says
	`GET /projects/:id` and `ProjectJson` is of use only when a route has that path
	and its action sends that type.

	How: `collectApi` and `collectActions` record the types while the classes
	compile, in any order. `finish` finds the route of each function, and then the
	`render({json: ...})` and `jsonBody(...)` calls in the method of its action.

	Boundary: only what the compiler sees. Without a typed route file, or below the
	path of an engine (see `unseen`), a missing route is no error. A `render` with
	the status of an error is not compared, and one in another method is not found.
	A body that is no object, such as `jsonBody(LineList)`, is not compared.
**/
class RailsJsonApis {
	final calls:Array<JsonCall> = [];
	final actions:Map<String, TypedExpr> = [];

	/**
		The parts of the route file with routes that the compiler does not see: the
		path of an engine, a line such as `devise_for :users`, or `/` for any path.
	**/
	public final unseen:Array<String> = [];

	public function new() {}

	public function collectApi(type:ClassType):Void {
		if (!Lambda.exists(type.interfaces, item -> item.t.toString() == "rails.routing.JsonApi")) {
			return;
		}
		for (field in type.statics.get()) {
			switch [field.meta.extract(JsonApiMacro.REQUEST_META), TypeTools.follow(field.type)] {
				case [[{params: [method, path, body]}], TFun(args, result)]:
					var bodyName = metadataStringLiteral(body);
					calls.push({
						name: type.name + "." + field.name,
						method: metadataStringLiteral(method),
						path: metadataStringLiteral(path),
						result: result,
						body: Lambda.find(args, arg -> arg.name == bodyName)?.t,
						pos: field.pos
					});
				case _:
			}
		}
	}

	/** Records the public methods of one controller, `controller` being its path in a route. **/
	public function collectActions(controller:String, methods:Array<ClassFuncData>):Void {
		for (method in methods) {
			if (!method.isStatic && method.expr != null) {
				actions.set(controller + "#" + RubyNaming.toMethodName(method.field.name), method.expr);
			}
		}
	}

	public function finish(routes:Map<String, Array<RailsActionRoute>>):Void {
		for (call in calls) {
			var problem = problemOf(call.result) ?? problemOf(call.body);
			if (problem != null) {
				Context.reportError(problem, call.pos);
				continue;
			}
			var target = findRoute(call, routes);
			var action = target == null ? null : actions.get(target);
			if (action != null) {
				compare(call, target, action);
			}
		}
	}

	static function problemOf(type:Null<Type>):Null<String> {
		return type == null || isVoid(type) ? null : JsonValues.problem(type, true);
	}

	/** The actions of each route that has `path`, with any method. **/
	static function targetsOf(path:String, routes:Map<String, Array<RailsActionRoute>>):Array<{target:String, verbs:Array<String>}> {
		var wanted = shape(path);
		var out = [
			for (target => list in routes)
				for (route in list)
					if (shape(route.path) == wanted || shape(RailsRoutePattern.required(route.path)) == wanted)
						{target: target, verbs: route.verbs}
		];
		out.sort((left, right) -> Reflect.compare(left.target, right.target));
		return out;
	}

	/** The action that answers `call`, or null when it is not known or does not exist. **/
	function findRoute(call:JsonCall, routes:Map<String, Array<RailsActionRoute>>):Null<String> {
		var samePath = targetsOf(call.path, routes);
		var found = samePath.filter(route -> route.verbs.contains(call.method));
		if (found.length > 0) {
			// Two routes can differ only in a constraint. Then nothing says which one answers.
			return Lambda.exists(found, route -> route.target != found[0].target) ? null : found[0].target;
		}
		if (routes.keys().hasNext() && !canBeUnseen(call.path)) {
			var verbs:Array<String> = [];
			for (route in samePath) {
				for (verb in route.verbs) {
					if (!verbs.contains(verb)) {
						verbs.push(verb);
					}
				}
			}
			fail('${call.name}: no route of the app answers ${call.method} ${call.path}.' + (verbs.length == 0 ? "" : ' This path has ${verbs.join(", ")}.'),
				call.pos);
		}
		return null;
	}

	/** True when one of the `unseen` parts names the first segment of `path`. **/
	function canBeUnseen(path:String):Bool {
		var first = path.split("/")[1].split(".")[0];
		return Lambda.exists(unseen, part -> part == "/" || ~/[^A-Za-z0-9_-]+/g.split(part).contains(first));
	}

	/** A path with `:` for each segment name, and without the format: `/todos/:id.json` is the route `/todos/:id`. **/
	static function shape(path:String):String {
		var plain = StringTools.endsWith(path, ".json") ? path.substr(0, path.length - 5) : path;
		return ~/:[A-Za-z0-9_]+/g.replace(StringTools.startsWith(plain, "/") ? plain : "/" + plain, ":");
	}

	static function compare(call:JsonCall, target:String, action:TypedExpr):Void {
		function visit(expr:TypedExpr):Void {
			switch (expr.expr) {
				case TCall({expr: TField(_, access)}, [options]) if (fieldAccessRawName(access) == "render"):
					var json = renderedJson(options);
					if (json != null && !agree(json.t, call.result)) {
						fail('$target renders ${typeName(json.t)}, and ${call.name} gives the client ${typeName(call.result)}.' + advice(call.result),
							json.pos);
					}
				case TVar({t: TType(_.toString() => "rails.action_controller.JsonBodyOf", [read])}, _) if (call.body != null):
					if (!agree(call.body, read)) {
						fail('$target reads ${typeName(read)}, and ${call.name} sends ${typeName(call.body)}.' + advice(read), call.pos);
					}
				case _:
			}
			TypedExprTools.iter(expr, visit);
		}
		visit(action);
	}

	/** The value of a `json` option, when the answer is no error. **/
	static function renderedJson(options:TypedExpr):Null<TypedExpr> {
		var json:Null<TypedExpr> = null;
		switch (unwrapTypedExpr(options).expr) {
			case TObjectDecl(fields):
				for (field in fields) {
					if (field.name == "json") {
						json = payload(field.expr);
					} else if (field.name == "status" && !isSuccess(field.expr)) {
						return null;
					}
				}
			case _:
		}
		return json;
	}

	/** The value before `RenderJson` took its type. Haxe inlines its conversion as `{ var this1; this1 = cast value; cast this1; }`. **/
	static function payload(expr:TypedExpr):TypedExpr {
		if (!isRenderJson(expr.t) && !TypeTools.follow(expr.t).match(TDynamic(_))) {
			return expr;
		}
		return switch (expr.expr) {
			case TParenthesis(inner) | TMeta(_, inner) | TCast(inner, null): payload(inner);
			case TBlock(parts):
				for (part in parts) {
					switch (part.expr) {
						case TVar(_, init) if (init != null): return payload(init);
						case TBinop(OpAssign, _, value): return payload(value);
						case _:
					}
				}
				expr;
			case _: expr;
		}
	}

	static function isRenderJson(type:Type):Bool {
		return type.match(TAbstract(_.toString() => "rails.action_controller.RenderJson", _));
	}

	static function isSuccess(status:TypedExpr):Bool {
		return switch (unwrapTypedExpr(status).expr) {
			case TConst(TString(name)): ["ok", "created", "accepted"].contains(name);
			case TConst(TInt(code)): code >= 200 && code < 300;
			case TField(_, access): ["ok", "created", "accepted"].contains(fieldAccessRawName(access));
			case _: false;
		}
	}

	/**
		Nothing is known about a value of an abstract that takes any payload, and so
		it agrees. `render` has already warned about a value such as a model.
	**/
	static function agree(sent:Type, wanted:Type):Bool {
		return isRenderJson(sent) || JsonValues.problem(sent, false) != null || (!isVoid(wanted) && Context.unify(sent, wanted));
	}

	static function isVoid(type:Type):Bool {
		return TypeTools.follow(type).match(TAbstract(_.toString() => "Void", _));
	}

	static function advice(type:Type):String {
		return isVoid(type) ? "" : ' Give both the type ${typeName(type)}.';
	}

	static function typeName(type:Type):String {
		return isVoid(type) ? "nothing (Void)" : TypeTools.toString(type);
	}

	static function fail(message:String, pos:Position):Void {
		Context.reportError(RailsDiagnosticCodes.tag(RailsDiagnosticCodes.JSON_API) + message, pos);
	}
}
#end
