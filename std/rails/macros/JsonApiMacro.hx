package rails.macros;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr;
import reflaxe.macros.EditorRequest;
import reflaxe.macros.UserCode;

/**
	Builds a class that implements `rails.routing.JsonApi`.

	Each function has the method and the path of its request as metadata. An
	argument with the name of a segment (`:id`) fills it. The other arguments of a
	GET or DELETE are the query. Another request can have one more argument: its
	body.

	The client build gets a body for each function, and a `Promise` as its result.
	The Ruby build keeps them as private functions with a
	`@:railsJsonRequest(method, path, body)` mark. So the server cannot call one, and
	`RailsJsonApis` has the types to compare. The class writes no Ruby. (Haxe
	removes an `extern` function before the compiler sees it.)
**/
class JsonApiMacro {
	/** Method, path, and the name of the body argument or "". **/
	public static inline final REQUEST_META = ":railsJsonRequest";

	static final METHODS = [
		":get" => "GET",
		":post" => "POST",
		":put" => "PUT",
		":patch" => "PATCH",
		":delete" => "DELETE"
	];

	public static function build():Null<Array<Field>> {
		return EditorRequest.declare(buildFields);
	}

	static function buildFields():Null<Array<Field>> {
		var type = Context.getLocalClass().get();
		if (type.isInterface) {
			return null;
		}
		if (!Context.defined("js")) {
			type.meta.add(":rubyNoEmit", [], type.pos);
		}
		var out:Array<Field> = [];
		for (field in Context.getBuildFields()) {
			try {
				out.push(request(field));
			} catch (error:haxe.macro.Expr.Error) {
				// One wrong function must not hide the next one.
				Context.reportError(error.message, error.pos);
			}
		}
		return out;
	}

	static function request(field:Field):Field {
		var routes = [for (entry in field.meta ?? []) if (METHODS.exists(entry.name)) entry];
		var fn = switch (field.kind) {
			case FFun(fn): fn;
			case _: null;
		}
		if (routes.length != 1 || fn == null || !(field.access ?? []).contains(AStatic) || fn.expr != null || fn.ret == null) {
			return
				UserCode.fail('${field.name}: a JsonApi has only functions such as `@:get("/projects/:id") static function show(id:Int):ProjectJson;`, with one method, a result type, and no body.',
				field.pos);
		}
		var method = METHODS[routes[0].name];
		var path = switch (routes[0].params) {
			case [{expr: EConst(CString(path, _))}] if (~/^\/(?!\/)[^?#()*\s]*$/.match(path)): path;
			case _: UserCode.fail('${field.name}: ${routes[0].name.substr(1)} needs a path of this app as a literal, such as "/projects/:id", without a query.',
					routes[0].pos);
		}
		var segments = segmentNames(path);
		for (segment in segments) {
			if (!Lambda.exists(fn.args, arg -> matches(arg, segment))) {
				UserCode.fail('${field.name}: the path has :$segment, and no argument has this name.', routes[0].pos);
			}
		}
		var others = fn.args.filter(arg -> !Lambda.exists(segments, segment -> matches(arg, segment)));
		var hasQuery = method == "GET" || method == "DELETE";
		if (!hasQuery && others.length > 1) {
			UserCode.fail('${field.name}: a $method has one body. Put ${[for (arg in others) arg.name].join(" and ")} in one structure.', field.pos);
		}
		var body = hasQuery || others.length == 0 ? null : others[0].name;
		return Context.defined("js") ? clientFunction(field, fn, method, path, hasQuery ? others : [], body) : declaration(field, fn, method, path, body);
	}

	/** `projectId` fills `:project_id` and `:projectId`. **/
	static function matches(arg:FunctionArg, segment:String):Bool {
		return arg.name == segment || ~/([a-z0-9])([A-Z])/g.replace(arg.name, "$1_$2").toLowerCase() == segment;
	}

	static function segmentNames(path:String):Array<String> {
		return [for (part in path.split(":").slice(1)) ~/[^A-Za-z0-9_].*$/.replace(part, "")];
	}

	static function declaration(field:Field, fn:Function, method:String, path:String, body:Null<String>):Field {
		return {
			name: field.name,
			doc: field.doc,
			pos: field.pos,
			access: [AStatic],
			meta: [
				{name: REQUEST_META, params: [macro $v{method}, macro $v{path}, macro $v{body ?? ""}], pos: field.pos},
				{name: ":keep", pos: field.pos}
			],
			kind: FFun({
				args: fn.args,
				params: fn.params,
				ret: fn.ret,
				expr: macro @:pos(field.pos) throw "Only a browser sends this request."
			})
		};
	}

	static function clientFunction(field:Field, fn:Function, method:String, path:String, query:Array<FunctionArg>, body:Null<String>):Field {
		var pos = field.pos;
		var result = fn.ret;
		var address = pathExpr(path, fn.args, pos);
		if (query.length > 0) {
			var values:Expr = {
				expr: EObjectDecl([
					for (arg in query)
						{field: arg.name, quotes: Quoted, expr: macro @:pos(pos) rails.routing.JsonRequest.text($i{arg.name})}
				]),
				pos: pos
			};
			address = macro @:pos(pos) $address + rails.routing.JsonRequest.query($values);
		}
		var send = body == null ? macro @:pos(pos) rails.routing.JsonRequest.send($v{method},
			$address) : macro @:pos(pos) rails.routing.JsonRequest.send($v{method}, $address, $i{body});
		return {
			name: field.name,
			doc: field.doc,
			pos: pos,
			access: [APublic, AStatic],
			meta: field.meta,
			kind: FFun({
				args: fn.args,
				params: fn.params,
				ret: macro :js.lib.Promise<$result>,
				expr: macro @:pos(pos) return $send
			})
		};
	}

	/** `"/projects/" + JsonRequest.segment(id) + "/tasks"` **/
	static function pathExpr(path:String, args:Array<FunctionArg>, pos:Position):Expr {
		var parts = path.split(":");
		var out = macro @:pos(pos) $v{parts[0]};
		for (part in parts.slice(1)) {
			var name = ~/[^A-Za-z0-9_].*$/.replace(part, "");
			var arg = Lambda.find(args, arg -> matches(arg, name));
			var rest = part.substr(name.length);
			out = macro @:pos(pos) $out + rails.routing.JsonRequest.segment($i{arg.name});
			if (rest != "") {
				out = macro @:pos(pos) $out + $v{rest};
			}
		}
		return out;
	}
}
#end
