package rails.macros;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.Type.ClassField;
import haxe.macro.Type.ClassType;
import haxe.macro.Type.MetaAccess;
import reflaxe.macros.EditorRequest;
import reflaxe.macros.TypingWarnings;
import reflaxe.macros.UserCode;
import reflaxe.ruby.naming.RubyNameSuggestions;
import reflaxe.ruby.naming.RubyNaming;
import reflaxe.ruby.naming.RubyNativePath;
import reflaxe.ruby.rails.RailsArtifactNamespace;
import reflaxe.ruby.rails.RailsDiagnosticText;
import reflaxe.ruby.rails.RailsInflections;
import reflaxe.ruby.rails.RailsModelTables;
import reflaxe.ruby.rails.RailsRoutePattern;
import rails.macros.RailsDiagnosticCodes;

typedef ResourceOptions = {
	only:Array<String>,
	except:Array<String>,
	param:String,
	?shallow:Bool,
	?concerns:Array<Expr>
}

typedef RouteOptions = {
	name:String
}

typedef ScopeOptions = {
	moduleName:String,
	name:String
}
#end

/**
	Typed Haxe authoring layer for Rails routes.

	Haxe macros can only transform syntax that the Haxe parser accepts, so
	RailsHx routes use a contextual field:

	```haxe
	@:railsRoutes
	class AppRoutes {
		static final routes = {
			root(to(TodosController, index));
			resources(Todo, TodosController, {only: [index, create]});
		};
	}
	```

	The calls below expand to compiler marker calls under `rails.routing`. The
	Ruby compiler consumes those markers, emits ordinary Rails `config/routes.rb`,
	and does not generate a Ruby `AppRoutes` class.
**/
class RoutesDsl {
	public static inline final STRICT_RESOURCE_NAMES_DEFINE = "reflaxe_ruby_strict_resource_names";

	public static macro function to(controller:Expr, ?action:Expr):Expr {
		#if macro
		var unfinished = EditorRequest.unfinishedCall(action, "action:Expr", [controller]);
		if (unfinished != null) {
			return unfinished;
		}
		var classType = controllerClass(controller, "to");
		if (EditorRequest.atCursor(action)) {
			return EditorRequest.nameAtCursor(action, Context.toComplexType(Context.getType(classType.module + "." + classType.name)));
		}
		var actionName = identifier(action, "to expects an action method reference such as index.");
		validateAction(classType, actionName, action.pos, "to");
		return macro @:pos(action.pos) rails.routing.RouteTarget.to($v{controllerPath(classType)}, $v{railsActionName(classType, actionName)});
		#else
		return macro null;
		#end
	}

	public static macro function externalTo(target:Expr):Expr {
		#if macro
		var parsed = externalTargetLiteral(target, "externalTo");
		return macro @:pos(target.pos) rails.routing.RouteTarget.external($v{parsed.controller}, $v{parsed.action});
		#else
		return macro null;
		#end
	}

	public static macro function root(target:Expr):Expr {
		return macro @:pos(target.pos) rails.routing.RouteDecl.root($target);
	}

	public static macro function get(path:Expr, target:Expr, ?options:Expr):Expr {
		return verb("get", path, target, options);
	}

	public static macro function post(path:Expr, target:Expr, ?options:Expr):Expr {
		return verb("post", path, target, options);
	}

	public static macro function patch(path:Expr, target:Expr, ?options:Expr):Expr {
		return verb("patch", path, target, options);
	}

	public static macro function put(path:Expr, target:Expr, ?options:Expr):Expr {
		return verb("put", path, target, options);
	}

	public static macro function delete(path:Expr, target:Expr, ?options:Expr):Expr {
		return verb("delete", path, target, options);
	}

	public static macro function options(path:Expr, target:Expr, ?options:Expr):Expr {
		return verb("options", path, target, options);
	}

	public static macro function head(path:Expr, target:Expr, ?options:Expr):Expr {
		return verb("head", path, target, options);
	}

	public static macro function match(path:Expr, target:Expr, verbs:Expr, ?options:Expr):Expr {
		#if macro
		var checkedPath = routePathLiteral(path, "match");
		var checkedVerbs = httpVerbList(verbs, "match via");
		var optionsInfo = routeOptions(options);
		return macro @:pos(path.pos) rails.routing.RouteDecl.match($v{checkedPath}, $target, $e{stringArray(checkedVerbs, verbs.pos)}, $v{optionsInfo.name});
		#else
		return macro null;
		#end
	}

	public static macro function routeName(name:Expr):Expr {
		#if macro
		return macro $v{routeNameLiteral(name, "routeName")};
		#else
		return macro null;
		#end
	}

	public static macro function paramName(name:Expr):Expr {
		#if macro
		return macro $v{routeNameLiteral(name, "paramName")};
		#else
		return macro null;
		#end
	}

	public static macro function resourceName(name:Expr):Expr {
		#if macro
		return macro $v{routeNameLiteral(name, "resourceName")};
		#else
		return macro null;
		#end
	}

	public static macro function rubyConst(name:Expr):Expr {
		#if macro
		return macro $v{rubyConstantLiteral(name, "rubyConst")};
		#else
		return macro null;
		#end
	}

	public static macro function at(path:Expr):Expr {
		#if macro
		return macro $v{routePathLiteral(path, "at")};
		#else
		return macro null;
		#end
	}

	public static macro function resources(model:Expr, ?controller:Expr, ?options:Expr, ?children:Expr):Expr {
		#if macro
		var unfinished = EditorRequest.unfinishedCall(controller, "controller:Expr", [model]);
		if (unfinished != null) {
			return unfinished;
		}
		var route = resourceRoute(model, "resources", false);
		var controllerType = controllerClass(controller, "resources");
		var optionsInfo = resourceOptions(options);
		for (action in optionsInfo.only) {
			validateAction(controllerType, action, options == null ? controller.pos : options.pos, "resources only");
		}
		for (action in optionsInfo.except) {
			validateAction(controllerType, action, options == null ? controller.pos : options.pos, "resources except");
		}
		return macro @:pos(model.pos) rails.routing.RouteDecl.resources($v{route.name}, $v{controllerPath(controllerType)},
			$e{stringArray([for (action in optionsInfo.only) railsActionName(controllerType, action)], model.pos)},
			$e{stringArray([for (action in optionsInfo.except) railsActionName(controllerType, action)], model.pos)}, $v{optionsInfo.param},
			$e{resourceChildren(optionsInfo, children, model.pos)}, $v{route.modelNamespace}, $v{optionsInfo.shallow == true});
		#else
		return macro null;
		#end
	}

	public static macro function resource(model:Expr, ?controller:Expr, ?options:Expr, ?children:Expr):Expr {
		#if macro
		var unfinished = EditorRequest.unfinishedCall(controller, "controller:Expr", [model]);
		if (unfinished != null) {
			return unfinished;
		}
		var route = resourceRoute(model, "resource", true);
		var controllerType = controllerClass(controller, "resource");
		var optionsInfo = resourceOptions(options);
		if (optionsInfo.shallow == true) {
			Context.error("resource has no option shallow: its path has no id, so Rails ignores the option. Write it on resources(...).", options.pos);
		}
		for (action in optionsInfo.only) {
			validateAction(controllerType, action, options == null ? controller.pos : options.pos, "resource only");
		}
		for (action in optionsInfo.except) {
			validateAction(controllerType, action, options == null ? controller.pos : options.pos, "resource except");
		}
		return macro @:pos(model.pos) rails.routing.RouteDecl.resource($v{route.name}, $v{controllerPath(controllerType)},
			$e{stringArray([for (action in optionsInfo.only) railsActionName(controllerType, action)], model.pos)},
			$e{stringArray([for (action in optionsInfo.except) railsActionName(controllerType, action)], model.pos)}, $v{optionsInfo.param},
			$e{resourceChildren(optionsInfo, children, model.pos)}, $v{route.modelNamespace});
		#else
		return macro null;
		#end
	}

	public static macro function collection(children:Expr):Expr {
		#if macro
		return macro @:pos(children.pos) rails.routing.RouteDecl.collection($e{routeDeclArray(children, children.pos)});
		#else
		return macro null;
		#end
	}

	public static macro function member(children:Expr):Expr {
		#if macro
		return macro @:pos(children.pos) rails.routing.RouteDecl.member($e{routeDeclArray(children, children.pos)});
		#else
		return macro null;
		#end
	}

	public static macro function namespace(name:Expr, children:Expr):Expr {
		#if macro
		var checkedName = routeNameLiteral(name, "namespace");
		return macro @:pos(name.pos) rails.routing.RouteDecl.namespace($v{checkedName}, $e{routeDeclArray(children, children.pos)});
		#else
		return macro null;
		#end
	}

	public static macro function scope(path:Expr, optionsOrChildren:Expr, ?children:Expr):Expr {
		#if macro
		var checkedPath = routePathLiteral(path, "scope");
		var optionsInfo = children == null ? {moduleName: "", name: ""} : scopeOptions(optionsOrChildren);
		var childExpr = children == null ? optionsOrChildren : children;
		return macro @:pos(path.pos) rails.routing.RouteDecl.scope($v{checkedPath}, $v{optionsInfo.moduleName}, $v{optionsInfo.name},
			$e{routeDeclArray(childExpr, childExpr.pos)});
		#else
		return macro null;
		#end
	}

	public static macro function controller(controller:Expr, children:Expr):Expr {
		#if macro
		var classType = controllerClass(controller, "controller");
		return macro @:pos(controller.pos) rails.routing.RouteDecl.controller($v{controllerPath(classType)}, $e{routeDeclArray(children, children.pos)});
		#else
		return macro null;
		#end
	}

	public static macro function defaults(values:Expr, children:Expr):Expr {
		#if macro
		var options = routeOptionFragments(values, "defaults", false);
		return macro @:pos(values.pos) rails.routing.RouteDecl.defaults($e{stringArray(options, values.pos)}, $e{routeDeclArray(children, children.pos)});
		#else
		return macro null;
		#end
	}

	public static macro function constraints(values:Expr, children:Expr):Expr {
		#if macro
		var options = routeOptionFragments(values, "constraints", true);
		return macro @:pos(values.pos) rails.routing.RouteDecl.constraints($e{stringArray(options, values.pos)}, $e{routeDeclArray(children, children.pos)});
		#else
		return macro null;
		#end
	}

	public static macro function rx(pattern:Expr):Expr {
		#if macro
		// `rx(...)` is intentionally a tiny checked carrier for Rails segment
		// regexes. It lets `constraints({id: rx("[0-9]+")}, ...)` keep regexes
		// literal-only and reject Rails-invalid anchors before Ruby is emitted.
		return macro @:pos(pattern.pos) ($v{routeRegexLiteral(pattern, "rx")} : rails.routing.RouteRegex);
		#else
		return macro null;
		#end
	}

	public static macro function mountExternal(app:Expr, path:Expr, ?options:Expr):Expr {
		#if macro
		var checkedApp = rubyConstantLiteral(app, "mountExternal app");
		var checkedPath = routePathLiteral(path, "mountExternal at");
		var optionsInfo = routeOptions(options);
		return macro @:pos(app.pos) rails.routing.RouteDecl.mount($v{checkedApp}, $v{checkedPath}, $v{optionsInfo.name});
		#else
		return macro null;
		#end
	}

	public static macro function uncheckedRubyRoute(line:Expr):Expr {
		#if macro
		if (!Context.defined("railshx_allow_unchecked_routes")) {
			Context.error("uncheckedRubyRoute(...) requires -D railshx_allow_unchecked_routes. Prefer typed route declarations or checked escapes such as externalTo(...).",
				line.pos);
		}
		var checkedLine = rawRubyRouteLine(line, "uncheckedRubyRoute");
		return macro @:pos(line.pos) rails.routing.RouteDecl.rawRuby($v{checkedLine});
		#else
		return macro null;
		#end
	}

	/**
		Routes that several resources share. `concerns` or the option `concerns` of
		`resources` repeats them:

		```haxe
		concern("commentable", {
			resources(Comment, CommentsController, {only: [index, create]});
		});
		resources(Post, PostsController, {concerns: ["commentable"]});
		```

		Declare a concern at the top level, before its first use.
	**/
	public static macro function concern(name:Expr, children:Expr):Expr {
		#if macro
		return macro @:pos(name.pos) rails.routing.RouteDecl.concern($v{routeNameLiteral(name, "concern")}, $e{routeDeclArray(children, children.pos)});
		#else
		return macro null;
		#end
	}

	/** Repeats the routes of a `concern` here. **/
	public static macro function concerns(name:Expr):Expr {
		#if macro
		return concernUse(name);
		#else
		return macro null;
		#end
	}

	public static macro function shallow(children:Expr):Expr {
		#if macro
		return unsupportedRouteDsl("shallow routes", "Write the option on the outer resource: resources(Book, BooksController, {shallow: true}, { ... }).",
			children.pos);
		#else
		return macro null;
		#end
	}

	public static macro function shallowPath(path:Expr):Expr {
		#if macro
		return unsupportedRouteDsl("shallow routes",
			"The option {shallow: true} of resources uses the path of the enclosing scope. Use scope(...) for another path.", path.pos);
		#else
		return macro null;
		#end
	}

	public static macro function shallowPrefix(prefix:Expr):Expr {
		#if macro
		return unsupportedRouteDsl("shallow routes",
			"The option {shallow: true} of resources uses the name of the enclosing scope. Use scope(...) for another name.", prefix.pos);
		#else
		return macro null;
		#end
	}

	public static macro function drawExternal(name:Expr):Expr {
		#if macro
		return unsupportedRouteDsl("external route files",
			"RailsHx keeps route order explicit; split route files need checked file ownership and parity before drawExternal can be safe.", name.pos);
		#else
		return macro null;
		#end
	}

	/**
		Sends a GET request for `path` to another place:
		`redirect("stories/:id", "/articles/%{id}")`.

		`destination` is a path that starts with `/`, or a full URL. `%{id}` is the
		value of the segment `:id`. The status is 301, which browsers keep for a long
		time; `{status: 302}` is for a redirect that can change.
	**/
	public static macro function redirect(path:Expr, destination:Expr, ?options:Expr):Expr {
		#if macro
		var checkedPath = routePathLiteral(path, "redirect");
		var target = redirectDestination(destination, checkedPath);
		var given = redirectOptions(options);
		return macro @:pos(path.pos) rails.routing.RouteDecl.redirect($v{checkedPath}, $v{target}, $v{given.status}, $v{given.name});
		#else
		return macro null;
		#end
	}

	public static macro function direct(name:Expr, children:Expr):Expr {
		#if macro
		return unsupportedRouteDsl("direct route helpers",
			"direct helpers are helper-generation macros; RailsHx needs a typed helper contract before emitting them.", name.pos);
		#else
		return macro null;
		#end
	}

	public static macro function resolve(model:Expr, children:Expr):Expr {
		#if macro
		return unsupportedRouteDsl("resolve route helpers",
			"resolve helpers affect polymorphic route generation and are deferred until typed polymorphic helper contracts exist.", model.pos);
		#else
		return macro null;
		#end
	}

	#if macro
	static function unsupportedRouteDsl(feature:String, details:String, pos:Position):Expr {
		// These are deliberately real macro entry points, not missing
		// identifiers: users get a RailsHx routing diagnostic for known Rails
		// surfaces that are intentionally deferred instead of a generic Haxe
		// name-resolution error.
		Context.error("RailsHx route DSL does not support " + feature + " yet. " + details, pos);
		return macro null;
	}

	static function concernUse(name:Expr):Expr {
		return macro @:pos(name.pos) rails.routing.RouteDecl.concerns($v{routeNameLiteral(name, "concerns")});
	}

	/** The option `concerns` gives the same routes as `concerns(...)` calls at the start of the block. **/
	static function resourceChildren(options:ResourceOptions, children:Null<Expr>, pos:Position):Expr {
		var own = routeDeclArray(children, pos);
		var used = [for (name in options.concerns ?? []) concernUse(name)];
		return switch (own.expr) {
			case EArrayDecl(values): {expr: EArrayDecl(used.concat(values)), pos: own.pos};
			case _: own;
		}
	}

	static function boolOption(expr:Expr, context:String):Bool {
		return switch (unwrap(expr).expr) {
			case EConst(CIdent("true")): true;
			case EConst(CIdent("false")): false;
			case _:
				Context.error(context + " must be true or false.", expr.pos);
				false;
		}
	}

	/**
		The destination of a `redirect`, with checked `%{name}` parts.

		Why the text before the first part matters: Rails decodes a segment and puts
		it into the destination, and a segment can hold an encoded slash. With
		`redirect("/%{slug}")`, a link to `/go/%2Fevil.com` sends the browser to
		`//evil.com`, another site. Fixed text in front keeps the site fixed.
	**/
	static function redirectDestination(expr:Expr, path:String):String {
		var value = stringLiteral(expr, "redirect destination");
		if (!~/^(\/([^\/].*)?|https?:\/\/[^\/?#]+.*)$/.match(value) || ~/[\\\s"'<>]/.match(value)) {
			Context.error('redirect destination must be a path such as "/articles" or a URL such as "https://example.com/articles".', expr.pos);
		}
		var part = ~/%\{([^}]*)\}/;
		if (part.match(value) && !~/^(\/[^\/%?#]|https?:\/\/[^\/%?#]+[\/?#])/.match(part.matchedLeft())) {
			Context.error("redirect destination needs fixed text before "
				+ part.matched(0)
				+ ', such as "/articles/%{id}". The value comes from the request, and without that text it can send the browser to another site.',
				expr.pos);
		}
		var required = RailsRoutePattern.segments(RailsRoutePattern.required(path));
		var rest = value;
		while (part.match(rest)) {
			var name = part.matched(1);
			if (!required.contains(name)) {
				var why = RailsRoutePattern.segments(path)
					.contains(name) ? ' is optional in "$path", and Rails raises when it is missing. Write two redirects.' : ' is no segment of "$path".'
						+ RubyNameSuggestions.hint(name, required);
				Context.error("redirect destination: " + name + why, expr.pos);
			}
			rest = part.matchedRight();
		}
		return value;
	}

	static function redirectOptions(options:Null<Expr>):{status:Int, name:String} {
		var given = {status: 301, name: ""};
		if (options == null || isNullLiteral(options)) {
			return given;
		}
		switch (optionsOf(options)) {
			case EObjectDecl(fields):
				for (field in fields) {
					switch (field.field) {
						case "asName":
							given.name = routeNameLiteral(field.expr, "redirect asName");
						case "status":
							given.status = switch (unwrap(field.expr).expr) {
								case EConst(CInt(code)) if (["301", "302", "303", "307", "308"].contains(code)): Std.parseInt(code);
								case _:
									Context.error("redirect status must be 301, 302, 303, 307 or 308.", field.expr.pos);
									301;
							};
						case other:
							Context.error('redirect unsupported option "$other". Supported options are status and asName.', field.expr.pos);
					}
				}
			case _:
				Context.error("redirect options must be an object literal.", options.pos);
		}
		return given;
	}

	static function verb(method:String, path:Expr, target:Expr, ?options:Expr):Expr {
		var checkedPath = routePathLiteral(path, method);
		var optionsInfo = routeOptions(options);
		return macro @:pos(path.pos) rails.routing.RouteDecl.verb($v{method}, $v{checkedPath}, $target, $v{optionsInfo.name});
	}

	static function routeDeclArray(children:Null<Expr>, pos:Position):Expr {
		if (children == null || isNullLiteral(children)) {
			return {expr: EArrayDecl([]), pos: pos};
		}
		var entries = switch (unwrap(children).expr) {
			case EBlock(values): values;
			case EArrayDecl(values): values;
			case _: [children];
		}
		return {expr: EArrayDecl(entries), pos: children.pos};
	}

	static function controllerClass(expr:Expr, context:String):ClassType {
		return switch (Context.typeExpr(expr).expr) {
			case TTypeExpr(TClassDecl(classRef)):
				var classType = classRef.get();
				if (!hasMeta(classType.meta, ":railsController") && !hasMeta(classType.meta, ":railsExternalController")) {
					Context.error(context + " expects a @:railsController or @:railsExternalController class reference.", expr.pos);
				}
				classType;
			case _:
				Context.error(context + " expects a controller class reference.", expr.pos);
				null;
		}
	}

	static function modelClass(expr:Expr, context:String):ClassType {
		return switch (Context.typeExpr(expr).expr) {
			case TTypeExpr(TClassDecl(classRef)):
				var classType = classRef.get();
				if (!hasMeta(classType.meta, ":railsModel")) {
					Context.error(context + " expects a @:railsModel class reference.", expr.pos);
				}
				classType;
			case _:
				Context.error(context + " expects a model class reference.", expr.pos);
				null;
		}
	}

	/**
		The resource name of `resources(...)` or `resource(...)`, and the Rails
		namespace key of the model it comes from: `billing` for
		`models.billing.Invoice`, empty for `resourceName(...)` and for a model
		without a namespace.

		The macro cannot see an enclosing `namespace(...)`, because Haxe expands
		the outer call first. The compiler reads the key and writes a model's
		name relative to that namespace (`RailsRoutesCompiler`), so a model with
		the table `billing_invoices` routes as `resources :invoices` inside
		`namespace :billing`.
	**/
	static function resourceRoute(expr:Expr, context:String, singular:Bool):{name:String, modelNamespace:String} {
		switch (unwrap(expr).expr) {
			case ECall(callee, [arg]):
				switch (unwrap(callee).expr) {
					case EConst(CIdent("resourceName")):
						return {name: routeNameLiteral(arg, context + " resourceName"), modelNamespace: ""};
					case _:
				}
			case _:
		}
		var classType = modelClass(expr, context);
		return {
			name: singular ? modelSingularRouteName(classType, expr.pos) : modelRouteName(classType),
			modelNamespace: RailsArtifactNamespace.modelKeyPrefix(RubyNativePath.identity(classType, "models").pack)
		};
	}

	/** The options object of a route. Haxe reads an empty `{}` as a block, and it means no options. **/
	static function optionsOf(options:Expr):ExprDef {
		return switch (unwrap(options).expr) {
			case EBlock([]): EObjectDecl([]);
			case given: given;
		}
	}

	static function resourceOptions(options:Null<Expr>):ResourceOptions {
		if (options == null || isNullLiteral(options)) {
			return {only: [], except: [], param: ""};
		}
		return switch (optionsOf(options)) {
			case EObjectDecl(fields):
				var only:Null<Array<String>> = null;
				var except:Null<Array<String>> = null;
				var param = "";
				var shallow = false;
				var concerns:Array<Expr> = [];
				for (field in fields) {
					switch (field.field) {
						case "only":
							only = actionList(field.expr, "resources only");
						case "except":
							except = actionList(field.expr, "resources except");
						case "param":
							param = routeNameLiteral(field.expr, "resources param");
						case "shallow":
							shallow = boolOption(field.expr, "resources shallow");
						case "concerns":
							concerns = switch (unwrap(field.expr).expr) {
								case EArrayDecl(names): names;
								case _: [field.expr];
							};
						case other:
							Context.error('resources unsupported option "$other". Supported options are only, except, param, shallow, and concerns.',
								field.expr.pos);
					}
				}
				if (only != null && except != null) {
					Context.error("resources cannot combine only and except; choose one Rails route filter.", options.pos);
				}
				{
					only: only == null ? [] : only,
					except: except == null ? [] : except,
					param: param,
					shallow: shallow,
					concerns: concerns
				};
			case _:
				Context.error("resources options must be an object literal.", options.pos);
				{only: [], except: [], param: ""};
		}
	}

	static function routeOptions(options:Null<Expr>):RouteOptions {
		if (options == null || isNullLiteral(options)) {
			return {name: ""};
		}
		return switch (optionsOf(options)) {
			case EObjectDecl(fields):
				var name = "";
				for (field in fields) {
					switch (field.field) {
						case "asName":
							name = routeNameLiteral(field.expr, "route asName");
						case other:
							Context.error('route unsupported option "$other". Supported option is asName.', field.expr.pos);
					}
				}
				{name: name};
			case _:
				Context.error("route options must be an object literal.", options.pos);
				{name: ""};
		}
	}

	static function scopeOptions(options:Null<Expr>):ScopeOptions {
		if (options == null || isNullLiteral(options)) {
			return {moduleName: "", name: ""};
		}
		return switch (optionsOf(options)) {
			case EObjectDecl(fields):
				var moduleName = "";
				var name = "";
				for (field in fields) {
					switch (field.field) {
						case "moduleName":
							moduleName = routeNameLiteral(field.expr, "scope moduleName");
						case "asName":
							name = routeNameLiteral(field.expr, "scope asName");
						case other:
							Context.error('scope unsupported option "$other". Supported options are moduleName and asName.', field.expr.pos);
					}
				}
				{moduleName: moduleName, name: name};
			case _:
				Context.error("scope options must be an object literal.", options.pos);
				{moduleName: "", name: ""};
		}
	}

	static function routeOptionFragments(options:Expr, context:String, allowRegex:Bool):Array<String> {
		return switch (optionsOf(options)) {
			case EObjectDecl(fields):
				if (fields.length == 0) {
					Context.error(context + " options must include at least one checked literal option.", options.pos);
				}
				[
					for (field in fields) {
						validateRubyOptionKey(field.field, field.expr.pos, context);
						field.field + ": " + routeOptionValue(field.expr, context + " " + field.field, allowRegex);
					}
				];
			case _:
				Context.error(context + " options must be an object literal.", options.pos);
				[];
		}
	}

	static function routeOptionValue(expr:Expr, context:String, allowRegex:Bool):String {
		return switch (unwrap(expr).expr) {
			case ECall(callee, [arg]):
				switch (unwrap(callee).expr) {
					case EConst(CIdent("rx")) if (allowRegex):
						// `regexSource` escapes a `#` that would start Ruby interpolation, so
						// the `/.../` literal cannot run code when config/routes.rb loads.
						"/" + reflaxe.ruby.ast.RubyStringLiteral.regexSource(routeRegexLiteral(arg, context)) + "/";
					case EConst(CIdent("rx")):
						Context.error(context + " does not accept rx(...); regex constraints are only valid in constraints(...).", expr.pos);
						"";
					case _:
						Context.error(context + " must be a literal String, number, Bool, or rx(...) constraint.", expr.pos);
						"";
				}
			case EConst(CString(value, _)):
				reflaxe.ruby.ast.RubyStringLiteral.quote(value);
			case EConst(CInt(value)) | EConst(CFloat(value)):
				value;
			case EConst(CIdent("true")):
				"true";
			case EConst(CIdent("false")):
				"false";
			case _:
				Context.error(context + " must be a literal String, number, Bool, or rx(...) constraint.", expr.pos);
				"";
		}
	}

	static function validateRubyOptionKey(key:String, pos:Position, context:String):Void {
		if (!~/^[a-z][a-z0-9_]*$/.match(key)) {
			Context.error(context + ' option key "$key" must be snake_case so it can lower to a safe Ruby keyword.', pos);
		}
	}

	static function routeRegexLiteral(expr:Expr, context:String):String {
		var value = stringLiteral(expr, context);
		if (value == "") {
			Context.error(context + " regex must not be empty.", expr.pos);
		}
		for (i in 0...value.length) {
			var code = value.charCodeAt(i);
			var ch = value.charAt(i);
			if (code < 32 || ch == "/") {
				Context.error(context + " regex contains a character RailsHx cannot safely emit inside a Ruby /.../ route constraint.", expr.pos);
			}
			if (ch == "^" || ch == "$") {
				Context.error(context
					+ " regex constraints must not use anchors (^ or $); Rails route segment constraints are already anchored by the router.",
					expr.pos);
			}
		}
		if (value.indexOf("\\A") >= 0 || value.indexOf("\\z") >= 0 || value.indexOf("\\Z") >= 0) {
			Context.error(context + " regex constraints must not use absolute anchors such as \\A or \\z.", expr.pos);
		}
		// An unpaired final backslash would escape the closing `/` of the Ruby
		// literal, so the rest of the route line would become regex source.
		var trailingBackslashes = 0;
		while (trailingBackslashes < value.length && value.charAt(value.length - 1 - trailingBackslashes) == "\\") {
			trailingBackslashes++;
		}
		if (trailingBackslashes % 2 == 1) {
			Context.error(context + " regex must not end with an unpaired backslash.", expr.pos);
		}
		return value;
	}

	static function routePathLiteral(expr:Expr, context:String):String {
		var value = wrappedStringLiteral(expr, ["at"], context + " path");
		if (value == "") {
			Context.error(context + " path must not be empty.", expr.pos);
		}
		if (value.indexOf("\\") >= 0 || value.indexOf("..") >= 0) {
			Context.error(context + " path must be a safe Rails route literal without backslashes or traversal.", expr.pos);
		}
		for (i in 0...value.length) {
			var code = value.charCodeAt(i);
			if (code < 32 || value.charAt(i) == "\"" || value.charAt(i) == "'") {
				Context.error(context + " path contains an unsafe character.", expr.pos);
			}
		}
		validateRoutePathSyntax(value, context, expr.pos);
		return value;
	}

	static function validateRoutePathSyntax(value:String, context:String, pos:Position):Void {
		var optionalDepth = 0;
		var i = 0;
		while (i < value.length) {
			var ch = value.charAt(i);
			switch (ch) {
				case "(":
					optionalDepth++;
					if (optionalDepth > 1) {
						Context.error(context + " path optional segments cannot be nested.", pos);
					}
				case ")":
					optionalDepth--;
					if (optionalDepth < 0) {
						Context.error(context + " path has an unmatched optional segment close.", pos);
					}
				case ":":
					i = validateRoutePathIdentifier(value, i + 1, context + " path param", pos);
				case "*":
					i = validateRoutePathIdentifier(value, i + 1, context + " path glob", pos);
				case _:
			}
			i++;
		}
		if (optionalDepth != 0) {
			Context.error(context + " path has an unclosed optional segment.", pos);
		}
	}

	static function validateRoutePathIdentifier(value:String, start:Int, context:String, pos:Position):Int {
		if (start >= value.length || !isIdentifierStart(value.charCodeAt(start))) {
			Context.error(context + " must have a name like :id or *path.", pos);
			return start;
		}
		var i = start + 1;
		while (i < value.length && isIdentifierPart(value.charCodeAt(i))) {
			i++;
		}
		return i - 1;
	}

	static function isIdentifierStart(code:Int):Bool {
		return (code >= "A".code && code <= "Z".code) || (code >= "a".code && code <= "z".code) || code == "_".code;
	}

	static function isIdentifierPart(code:Int):Bool {
		return isIdentifierStart(code) || (code >= "0".code && code <= "9".code);
	}

	static function routeNameLiteral(expr:Expr, context:String):String {
		var value = switch (unwrap(expr).expr) {
			case ECall(callee, [arg]):
				switch (unwrap(callee).expr) {
					case EConst(CIdent("routeName")) | EConst(CIdent("paramName")):
						stringLiteral(arg, context);
					case _:
						stringLiteral(expr, context);
				}
			case _:
				stringLiteral(expr, context);
		}
		if (!~/^[a-z][a-z0-9_]*$/.match(value)) {
			Context.error(context + ' must be a snake_case literal such as "admin_posts".', expr.pos);
		}
		return value;
	}

	static function externalTargetLiteral(expr:Expr, context:String):{controller:String, action:String} {
		var value = stringLiteral(expr, context);
		var parts = value.split("#");
		if (parts.length != 2 || parts[0] == "" || parts[1] == "") {
			Context.error(context + ' expects a literal Rails target such as "legacy/posts#show".', expr.pos);
		}
		var controller = parts[0];
		var action = parts.length > 1 ? parts[1] : "";
		if (!~/^[a-z][a-z0-9_]*(\/[a-z][a-z0-9_]*)*$/.match(controller)) {
			Context.error(context + " controller path must be a safe slash-separated Rails controller path.", expr.pos);
		}
		if (!~/^[a-z][a-z0-9_]*$/.match(action)) {
			Context.error(context + " action must be a safe snake_case Rails action name.", expr.pos);
		}
		return {controller: controller, action: action};
	}

	static function rubyConstantLiteral(expr:Expr, context:String):String {
		var value = wrappedStringLiteral(expr, ["rubyConst"], context);
		if (!~/^[A-Z][A-Za-z0-9_]*(::[A-Z][A-Za-z0-9_]*)*$/.match(value)) {
			Context.error(context + ' expects a safe Ruby constant path such as "Sidekiq::Web".', expr.pos);
		}
		return value;
	}

	static function rawRubyRouteLine(expr:Expr, context:String):String {
		var value = stringLiteral(expr, context);
		if (value == "") {
			Context.error(context + " line must not be empty.", expr.pos);
		}
		for (i in 0...value.length) {
			if (value.charCodeAt(i) < 32) {
				Context.error(context + " line must be a single-line literal without control characters.", expr.pos);
			}
		}
		return value;
	}

	static function wrappedStringLiteral(expr:Expr, wrappers:Array<String>, context:String):String {
		return switch (unwrap(expr).expr) {
			case ECall(callee, [arg]):
				switch (unwrap(callee).expr) {
					case EConst(CIdent(name)) if (wrappers.indexOf(name) != -1):
						stringLiteral(arg, context);
					case _:
						stringLiteral(expr, context);
				}
			case _:
				stringLiteral(expr, context);
		}
	}

	static function stringLiteral(expr:Expr, context:String):String {
		return switch (unwrap(expr).expr) {
			case EConst(CString(value, _)): value;
			case _:
				Context.error(context + " must be a literal string.", expr.pos);
				"";
		}
	}

	static function httpVerbList(expr:Expr, context:String):Array<String> {
		return switch (unwrap(expr).expr) {
			case EArrayDecl(values):
				if (values.length == 0) {
					Context.error(context + " must include at least one HTTP verb identifier.", expr.pos);
				}
				[for (value in values) httpVerb(value, context)];
			case _:
				[httpVerb(expr, context)];
		}
	}

	static function httpVerb(expr:Expr, context:String):String {
		var name = identifier(expr, context + " expects HTTP verb identifiers such as [GET, POST].");
		return switch (name) {
			case "GET": "get";
			case "POST": "post";
			case "PATCH": "patch";
			case "PUT": "put";
			case "DELETE": "delete";
			case "OPTIONS": "options";
			case "HEAD": "head";
			case _:
				Context.error(context + ' unsupported HTTP verb "$name". Supported verbs are GET, POST, PATCH, PUT, DELETE, OPTIONS, and HEAD.', expr.pos);
				"";
		}
	}

	static function actionList(expr:Expr, context:String):Array<String> {
		return switch (unwrap(expr).expr) {
			case EArrayDecl(values):
				[
					for (value in values)
						identifier(value, context + " expects action identifiers such as [index, create].")
				];
			case _:
				[
					identifier(expr, context + " expects action identifiers such as [index, create].")
				];
		}
	}

	static function validateAction(classType:ClassType, name:String, pos:Position, context:String):Void {
		if (classType == null || name == "") {
			return;
		}
		var field = findInstanceMethodIn(classType, name);
		if (field == null) {
			Context.error(RailsDiagnosticCodes.tag(RailsDiagnosticCodes.CONTROLLER_ACTION_MISSING)
				+ context
				+ " references missing controller action \""
				+ name
				+ "\". Declare a public instance method "
				+ name
				+ " on "
				+ classType.name
				+ ", or correct the name.",
				pos);
			return;
		}
		switch (field.kind) {
			case FMethod(_):
			case _:
				Context.error(context + ' reference "$name" is not a controller method.', pos);
		}
		// Rails dispatches public instance methods only, and the compiler emits
		// a private Haxe method as a private Ruby method (RailsActionVisibility).
		if (!field.isPublic) {
			Context.error(RailsDiagnosticText.controllerActionNotPublic(context, classType.name, name), pos);
		}
		if (name == "newAction" && railsActionName(classType, name) != "new") {
			Context.error(context + ' references "newAction", which must be annotated with @:native("new") so it lowers to the Rails :new action.', pos);
		}
	}

	static function findInstanceMethodIn(classType:ClassType, name:String):Null<ClassField> {
		for (field in classType.fields.get()) {
			if (field.name == name) {
				return field;
			}
		}
		if (classType.superClass != null) {
			return findInstanceMethodIn(classType.superClass.t.get(), name);
		}
		return null;
	}

	static function railsActionName(classType:ClassType, name:String):String {
		var field = findInstanceMethodIn(classType, name);
		if (field == null) {
			return RubyNaming.toMethodName(name);
		}
		var native = metaString(field.meta, ":native");
		return native == null ? RubyNaming.toMethodName(name) : native;
	}

	/** The controller name that a route uses for the class, such as `admin/posts`. **/
	public static function controllerPath(classType:ClassType):String {
		var external = metaString(classType.meta, ":railsExternalController");
		if (external != null) {
			return external;
		}
		// Same package rule as the compiler's output path and constant, so the
		// target names the class Rails loads: `controllers.admin.PostsController`
		// is `Admin::PostsController`, addressed by routes as `admin/posts`.
		var rubyPath = RubyNativePath.identity(classType, "controllers");
		var path = RailsArtifactNamespace.relativePath(rubyPath.pack, "controllers", rubyPath.name);
		var constant = RailsArtifactNamespace.constantPath(rubyPath.pack, "controllers", rubyPath.name);
		if (RailsArtifactNamespace.plainName(constant) != constant) {
			TypingWarnings.warn("Rails cannot dispatch a request to controllers."
				+ classType.pack.slice(classType.pack.indexOf("controllers") + 1).concat([classType.name]).join(".")
				+ ": it makes the constant "
				+ RailsArtifactNamespace.plainName(constant)
				+ " from the route, and the class is "
				+ constant
				+ " because Ruby has a constant with that name. Rename the package.",
				classType.pos);
		}
		var suffix = "_controller";
		return StringTools.endsWith(path, suffix) ? path.substr(0, path.length - suffix.length) : path;
	}

	static function modelRouteName(classType:ClassType):String {
		return RailsModelTables.tableName(classType);
	}

	/** `todo` for the table `todos`. An app can use the URL and the helpers of an irregular name such as `categorie`, so it stays, with a warning. **/
	static function modelSingularRouteName(classType:ClassType, pos:Position):String {
		var plural = modelRouteName(classType);
		var name = StringTools.endsWith(plural, "s") && plural.length > 1 ? plural.substr(0, plural.length - 1) : plural;
		var railsName = RailsInflections.singularize(plural);
		if (name != railsName) {
			var message = RailsDiagnosticCodes.tag(RailsDiagnosticCodes.ROUTE_RESOURCE_NAME)
				+ 'resource(${classType.name}) makes the route "$name". Rails has the singular "$railsName".'
				+ ' Write resourceName("$railsName") in place of ${classType.name}, or resourceName("$name") to keep the URL.';
			if (Context.defined(STRICT_RESOURCE_NAMES_DEFINE)) {
				UserCode.fail(message, pos);
			}
			TypingWarnings.warn(message + " Define " + STRICT_RESOURCE_NAMES_DEFINE + " to make this an error.", pos);
		}
		return name;
	}

	static function identifier(expr:Expr, message:String):String {
		return switch (unwrap(expr).expr) {
			case EConst(CIdent(name)): name;
			case _:
				Context.error(message, expr.pos);
				"";
		}
	}

	static function stringArray(values:Array<String>, pos:Position):Expr {
		return {
			expr: EArrayDecl([for (value in values) macro $v{value}]),
			pos: pos
		};
	}

	static function metaString(meta:MetaAccess, name:String):Null<String> {
		if (meta == null) {
			return null;
		}
		var entries = meta.extract(name);
		if (entries.length == 0 || entries[0].params == null || entries[0].params.length == 0) {
			return null;
		}
		return switch (entries[0].params[0].expr) {
			case EConst(CString(value, _)) if (value.length > 0): value;
			case _: null;
		}
	}

	static function hasMeta(meta:MetaAccess, name:String):Bool {
		return meta != null && meta.has(name);
	}

	static function isNullLiteral(expr:Expr):Bool {
		return switch (unwrap(expr).expr) {
			case EConst(CIdent("null")): true;
			case _: false;
		}
	}

	static function unwrap(expr:Expr):Expr {
		return switch (expr.expr) {
			case EParenthesis(inner) | ECheckType(inner, _) | EMeta(_, inner): unwrap(inner);
			case _: expr;
		}
	}
	#end
}
