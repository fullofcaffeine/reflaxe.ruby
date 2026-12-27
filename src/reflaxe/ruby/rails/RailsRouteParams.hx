package reflaxe.ruby.rails;

#if (macro || reflaxe_runtime)
import haxe.macro.Context;
import haxe.macro.Expr.Position;
import haxe.macro.Type.ClassType;
import haxe.macro.Type.TypedExpr;
import haxe.macro.TypedExprTools;
import rails.macros.RailsDiagnosticCodes;
import rails.macros.RoutesDsl;
import reflaxe.data.ClassFuncData;
import reflaxe.ruby.compiler.RubyMetadataLiterals.fieldAccessRawName;
import reflaxe.ruby.compiler.RubyMetadataLiterals.unwrapTypedExpr;
import reflaxe.ruby.compiler.RubyMethodFields;
import reflaxe.ruby.naming.RubyNameSuggestions;
import reflaxe.ruby.naming.RubyNaming;
import reflaxe.ruby.rails.RailsControllerLifecycle.RailsControllerLifecycleDecl;
import reflaxe.ruby.rails.RailsJsonApis.RailsActionRoute;

/** One `params().route("name")` call. **/
private typedef RouteParamRead = {
	final name:String;
	final pos:Position;
}

/** What one method of a controller reads from its route, and the other methods of the controller that it calls. **/
private typedef ControllerMethod = {
	final reads:Array<RouteParamRead>;
	final calls:Array<String>;
}

/** A controller that reads a route param. Method names are Ruby names. **/
private typedef ControllerReads = {
	final className:String;
	final methods:Map<String, ControllerMethod>;
	final lifecycle:RailsControllerLifecycleDecl;
}

/** Where Rails puts the routes of a block. **/
private typedef RoutePlace = {
	/** The path before each route. **/
	final path:String;

	/** The path of one record of the enclosing `resources`. **/
	final member:String;

	final module:String;

	/** The path of the `scope` and `namespace` blocks alone, without a resource. A shallow route starts with it. **/
	final outer:String;

	var shallow:Bool;
}

/**
	Checks each `params().route("name")` call against the routes of the app.

	Why: in Rails, a misspelled `params[:idd]` is nil, and the action then answers
	404 for every request. The compiler has the routes and the controllers, so it
	can compare the name with the segments of the path.

	How: `collect` records the calls of each controller, and `routes` records the
	routes of the `@:railsRoutes` class. Haxe can type them in either order, so
	`finish` compares them after all classes. A call counts for each action that
	reaches it: in its own body, in a method of the same controller that it calls,
	or in a `beforeAction` guard that covers it.

	Boundary: no report for a controller that no typed route names. Rails, an
	engine, or a raw route line can own that route, and the compiler does not see
	it.
**/
class RailsRouteParams {
	static final RESOURCES_ACTIONS = ["index", "create", "new", "edit", "show", "update", "destroy"];
	static final COLLECTION_ACTIONS = ["index", "create", "new"];
	static final ACTION_VERBS = ["create" => ["POST"], "update" => ["PATCH", "PUT"], "destroy" => ["DELETE"]];
	static final EVERY_VERB = ["GET", "POST", "PATCH", "PUT", "DELETE"];

	final controllers:Map<String, ControllerReads> = [];
	final paths:Map<String, Array<RailsActionRoute>> = [];

	/** The check of the `JsonApi` classes, which needs the same routes and controllers. **/
	public final jsonApis = new RailsJsonApis();

	public function new() {}

	/** True for the `Params` receiver of `get` and `route`. **/
	public static function isParams(expr:TypedExpr):Bool {
		return switch (expr.t) {
			case TInst(_.get() => type, _): type.name == "Params" && type.pack.join(".") == "rails.action_controller";
			case _: false;
		}
	}

	/** Records the route params that the methods of one `@:railsController` class read. **/
	public function collect(classType:ClassType, lifecycle:RailsControllerLifecycleDecl, funcFields:Array<ClassFuncData>):Void {
		jsonApis.collectActions(RoutesDsl.controllerPath(classType), RubyMethodFields.railsArtifactMethods(funcFields));
		var methods:Map<String, ControllerMethod> = [];
		var found = false;
		for (field in RubyMethodFields.railsArtifactMethods(funcFields)) {
			if (field.isStatic || field.expr == null) {
				continue;
			}
			var method:ControllerMethod = {reads: [], calls: []};
			readMethod(field.expr, method);
			found = found || method.reads.length > 0;
			methods.set(RubyNaming.toMethodName(field.field.name), method);
		}
		if (found) {
			controllers.set(RoutesDsl.controllerPath(classType), {className: classType.name, methods: methods, lifecycle: lifecycle});
		}
	}

	static function readMethod(expr:TypedExpr, method:ControllerMethod):Void {
		switch (expr.expr) {
			case TCall({expr: TField(target, access)}, [name]) if (fieldAccessRawName(access) == "route" && isParams(target)):
				switch (unwrapTypedExpr(name).expr) {
					case TConst(TString(value)):
						method.reads.push({name: RubyNaming.toLocalName(value), pos: name.pos});
					case _:
						Context.error('params().route(...) needs a String literal such as "id", so that the compiler can check it against the routes. Use params().get(name) for a computed name.',
							name.pos);
				}
			case TField({expr: TConst(TThis)}, access):
				method.calls.push(RubyNaming.toMethodName(fieldAccessRawName(access)));
			case _:
		}
		TypedExprTools.iter(expr, child -> readMethod(child, method));
	}

	/** Records the path of each route of the app. **/
	public function routes(decls:Array<RailsRouteDecl>):Void {
		addRoutes(decls, {
			path: "",
			member: "",
			module: "",
			outer: "",
			shallow: false
		});
	}

	/**
		Adds the routes of one block. In a `resources` block, `member` routes have the
		path of one record. A route directly in it has the key of the record under
		another name (`:todo_id`), as in Rails.
	**/
	function addRoutes(decls:Array<RailsRouteDecl>, place:RoutePlace):Void {
		for (decl in decls) {
			switch (decl.kind) {
				case "root":
					add(RailsRoutesEmitter.absoluteTarget(decl.target, place.module), place.path == "" ? "/" : place.path, ["GET"]);
				case "verb" | "match":
					var verbs = (decl.kind == "verb" ? [decl.verb] : decl.verbs).map(verb -> verb.toUpperCase());
					add(RailsRoutesEmitter.absoluteTarget(decl.target, place.module), join(place.path, decl.path), verbs.contains("ALL") ? EVERY_VERB : verbs);
				case "rawRuby":
					jsonApis.unseen.push("/");
				case "extension" | "mount":
					jsonApis.unseen.push(decl.extension == null ? decl.path : decl.extension.line);
				case "resources":
					addResources(decl, place);
				case "resource":
					var own = join(place.path, decl.name);
					for (action in resourceActions(decl, RESOURCES_ACTIONS.slice(1))) {
						add(decl.controller + "#" + action, own + (action == "new" || action == "edit" ? "/" + action : ""), verbsOf(action));
					}
					addRoutes(decl.children, within(place, own, own));
				case "member":
					addRoutes(decl.children, within(place, place.member, place.member));
				case "namespace" | "scope":
					var part = decl.kind == "scope" ? decl.path : decl.name;
					addRoutes(decl.children, {
						path: join(place.path, part),
						member: "",
						module: RailsRoutesEmitter.childModule(decl, place.module),
						outer: join(place.outer, part),
						shallow: place.shallow
					});
				case "concern":
					// Its routes exist only where `concerns` uses it.
				case _:
					addRoutes(decl.children, place);
			}
		}
	}

	/** With `shallow`, a route that has the id of a record leaves out the parents of the record. **/
	function addResources(decl:RailsRouteDecl, place:RoutePlace):Void {
		var shallow = place.shallow || decl.shallow == true;
		var collection = join(place.path, decl.name);
		var records = shallow ? join(place.outer, decl.name) : collection;
		var param = decl.param == "" ? "id" : decl.param;
		var record = records + "/:" + param;
		for (action in resourceActions(decl, RESOURCES_ACTIONS)) {
			add(decl.controller + "#" + action, switch (action) {
				case "new": collection + "/new";
				case "edit": record + "/edit";
				case _: COLLECTION_ACTIONS.contains(action) ? collection : record;
			}, verbsOf(action));
		}
		var nested = within(place, records + "/:" + RailsInflections.singularize(decl.name) + "_" + param, record);
		nested.shallow = shallow;
		addResourceChildren(decl.children, collection, nested);
	}

	function addResourceChildren(children:Array<RailsRouteDecl>, collection:String, nested:RoutePlace):Void {
		for (child in children) {
			switch (child.kind) {
				case "collection":
					addRoutes(child.children, within(nested, collection, nested.member));
				case "concerns":
					addResourceChildren(child.children, collection, nested);
				case _:
					addRoutes([child], nested);
			}
		}
	}

	static function within(place:RoutePlace, path:String, member:String):RoutePlace {
		return {
			path: path,
			member: member,
			module: place.module,
			outer: place.outer,
			shallow: place.shallow
		};
	}

	static function resourceActions(decl:RailsRouteDecl, all:Array<String>):Array<String> {
		return all.filter(action -> (decl.only.length == 0 || decl.only.contains(action)) && !decl.except.contains(action));
	}

	/** `(/:locale)` and `reports(/:year)` keep their own slash. **/
	static function join(path:String, child:String):String {
		var separate = child == "" || StringTools.startsWith(child, "/") || StringTools.startsWith(child, "(");
		return path + (separate ? "" : "/") + child;
	}

	static function verbsOf(action:String):Array<String> {
		return ACTION_VERBS.get(action) ?? ["GET"];
	}

	function add(target:String, path:String, verbs:Array<String>):Void {
		var route:RailsActionRoute = {verbs: verbs, path: path};
		var known = paths.get(target);
		if (known == null) {
			paths.set(target, [route]);
		} else {
			known.push(route);
		}
	}

	/** Reports each read of a segment that a route of the action does not have. Call it after all classes. **/
	public function finish():Void {
		jsonApis.finish(paths);
		var names = [for (name in controllers.keys()) name];
		names.sort(Reflect.compare);
		for (name in names) {
			var controller = controllers.get(name);
			var reported:Map<String, Bool> = [];
			var actions = [for (action in controller.methods.keys()) action];
			actions.sort(Reflect.compare);
			for (action in actions) {
				for (route in paths.get(name + "#" + action) ?? []) {
					for (read in reached(controller, action)) {
						checkRead(read, controller.className + "." + action, route.path, reported);
					}
				}
			}
		}
	}

	static function reached(controller:ControllerReads, action:String):Array<RouteParamRead> {
		var pending = [action];
		controller.lifecycle.each(decl -> {
			if (decl.kind == "before_action" && covers(decl.only, decl.except, action)) {
				pending.push(RubyNaming.toMethodName(decl.method));
			}
		});
		controller.lifecycle.each(decl -> {
			if (decl.kind == "skip_before_action" && covers(decl.only, decl.except, action)) {
				pending.remove(RubyNaming.toMethodName(decl.method));
			}
		});
		var out:Array<RouteParamRead> = [];
		var seen:Map<String, Bool> = [];
		while (pending.length > 0) {
			var name = pending.shift();
			var method = seen.exists(name) ? null : controller.methods.get(name);
			seen.set(name, true);
			if (method != null) {
				out = out.concat(method.reads);
				pending = pending.concat(method.calls);
			}
		}
		return out;
	}

	static function covers(only:Array<String>, except:Array<String>, action:String):Bool {
		return RailsControllerLifecycleDecl.railsLifecycleCoversAction(only.map(RubyNaming.toMethodName), except.map(RubyNaming.toMethodName), action);
	}

	static function checkRead(read:RouteParamRead, action:String, path:String, reported:Map<String, Bool>):Void {
		var required = RailsRoutePattern.segments(RailsRoutePattern.required(path));
		var key = Std.string(read.pos);
		if (required.contains(read.name) || reported.exists(key)) {
			return;
		}
		reported.set(key, true);
		var problem = if (RailsRoutePattern.segments(path).contains(read.name)) {
			'$action: the segment "${read.name}" of the route $path is optional. Use params().get("${read.name}"), which can be null.';
		} else {
			'$action: the route $path has no segment "${read.name}".' + RubyNameSuggestions.hint(read.name,
				required) + ' For a query parameter, use params().get("${read.name}").';
		}
		Context.reportError(RailsDiagnosticCodes.tag(RailsDiagnosticCodes.ROUTE_PARAM_UNKNOWN) + problem, read.pos);
	}
}
#end
