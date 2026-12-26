package reflaxe.ruby.rails;

#if (macro || reflaxe_runtime)
/**
	Renders the compiler-owned Rails route IR into ordinary `config/routes.rb`
	lines. Keeping this separate from `RubyCompiler` makes route output easier to
	snapshot and evolve without turning the compiler core into a Rails router.

	Typed route IR controllers are absolute Rails controller paths
	(`admin/posts` is `Admin::PostsController`); the route manifest and
	`rails routes` use the same form. Rails resolves a controller written in
	`config/routes.rb` relative to the enclosing `namespace` or
	`scope module:`, so the emitter tracks that module and writes each typed
	controller relative to it (`controllerRef`). An `externalTo` literal is the
	exception: it prints as written (`targetRef`).
**/
class RailsRoutesEmitter {
	public static function renderBody(decls:Array<RailsRouteDecl>):Array<String> {
		var body:Array<String> = [];
		for (decl in decls) {
			body = body.concat(renderDecl(decl, ""));
		}
		return body;
	}

	static function renderDecl(decl:RailsRouteDecl, module:String):Array<String> {
		return switch (decl.kind) {
			case "root":
				decl.target == null ? [] : [
					"root " + reflaxe.ruby.ast.RubyStringLiteral.quote(targetRef(decl.target, module))
				];
			case "verb":
				if (decl.target == null) {
					[];
				} else {
					var parts = [
						"to: " + reflaxe.ruby.ast.RubyStringLiteral.quote(targetRef(decl.target, module))
					];
					if (decl.name != "") {
						parts.push("as: " + rubySymbolLiteral(decl.name));
					}
					[
						decl.verb + " " + reflaxe.ruby.ast.RubyStringLiteral.quote(decl.path) + ", " + parts.join(", ")
					];
				}
			case "match":
				if (decl.target == null) {
					[];
				} else {
					var parts = [
						"to: " + reflaxe.ruby.ast.RubyStringLiteral.quote(targetRef(decl.target, module)),
						"via: [" + [for (verb in decl.verbs) rubySymbolLiteral(verb)].join(", ") + "]"
					];
					if (decl.name != "") {
						parts.push("as: " + rubySymbolLiteral(decl.name));
					}
					[
						"match " + reflaxe.ruby.ast.RubyStringLiteral.quote(decl.path) + ", " + parts.join(", ")
					];
				}
			case "redirect":
				var to = "redirect(" + reflaxe.ruby.ast.RubyStringLiteral.quote(decl.destination);
				if (decl.status != 301) {
					to += ", status: " + decl.status;
				}
				var parts = ["get " + reflaxe.ruby.ast.RubyStringLiteral.quote(decl.path), "to: " + to + ")"];
				if (decl.name != "") {
					parts.push("as: " + rubySymbolLiteral(decl.name));
				}
				[parts.join(", ")];
			case "concern":
				renderBlock("concern " + rubySymbolLiteral(decl.name), renderChildren(decl.children, decl.moduleName));
			case "concerns":
				["concerns " + rubySymbolLiteral(decl.name)];
			case "resources":
				renderResourceDecl(decl, "resources", module);
			case "resource":
				renderResourceDecl(decl, "resource", module);
			case "collection" | "member":
				if (decl.children.length == 0) {
					[];
				} else {
					renderBlock(decl.kind, renderChildren(decl.children, module));
				}
			case "namespace":
				renderBlock("namespace " + rubySymbolLiteral(decl.name), renderChildren(decl.children, joinModule(module, decl.name)));
			case "scope":
				var parts = ["scope " + reflaxe.ruby.ast.RubyStringLiteral.quote(decl.path)];
				if (decl.moduleName != "") {
					parts.push("module: " + reflaxe.ruby.ast.RubyStringLiteral.quote(decl.moduleName));
				}
				if (decl.name != "") {
					parts.push("as: " + rubySymbolLiteral(decl.name));
				}
				renderBlock(parts.join(", "), renderChildren(decl.children, joinModule(module, decl.moduleName)));
			case "controller":
				renderBlock("controller " + reflaxe.ruby.ast.RubyStringLiteral.quote(controllerRef(decl.controller, module)),
					renderChildren(decl.children, module));
			case "defaults":
				renderBlock("defaults " + decl.options.join(", "), renderChildren(decl.children, module));
			case "constraints":
				renderBlock("constraints " + decl.options.join(", "), renderChildren(decl.children, module));
			case "mount":
				var parts = [
					"mount " + decl.controller + " => " + reflaxe.ruby.ast.RubyStringLiteral.quote(decl.path)
				];
				if (decl.name != "") {
					parts.push("as: " + rubySymbolLiteral(decl.name));
				}
				[parts.join(", ")];
			case "extension":
				decl.extension == null ? [] : [decl.extension.line];
			case "rawRuby":
				[decl.controller];
			case _:
				[];
		}
	}

	/**
		Writes `resources`/`resource`. `controller:` is left out when it names the
		controller Rails picks anyway. For `resources :todos` Rails uses the
		resource name unchanged (`Resource#initialize`: `options[:controller] ||
		@name`), and the enclosing module applies the same way to both forms, so
		the option is redundant when the module-relative controller equals the
		name. For `resource :profile` Rails pluralizes the name through the app's
		inflections, which the compiler cannot see, so the option stays.
	**/
	static function renderResourceDecl(decl:RailsRouteDecl, keyword:String, module:String):Array<String> {
		var controller = controllerRef(decl.controller, module);
		var parts = [keyword + " " + rubySymbolLiteral(decl.name)];
		if (keyword != "resources" || controller != decl.name) {
			parts.push("controller: " + reflaxe.ruby.ast.RubyStringLiteral.quote(controller));
		}
		if (decl.only.length > 0) {
			parts.push("only: [" + [for (action in decl.only) rubySymbolLiteral(action)].join(", ") + "]");
		}
		if (decl.except.length > 0) {
			parts.push("except: [" + [for (action in decl.except) rubySymbolLiteral(action)].join(", ") + "]");
		}
		if (decl.param != "") {
			parts.push("param: " + rubySymbolLiteral(decl.param));
		}
		if (decl.shallow == true) {
			parts.push("shallow: true");
		}
		var head = parts.join(", ");
		if (decl.children.length == 0) {
			return [head];
		}
		return renderBlock(head, renderChildren(decl.children, module));
	}

	static function renderChildren(children:Array<RailsRouteDecl>, module:String):Array<String> {
		var lines:Array<String> = [];
		for (child in children) {
			lines = lines.concat(renderDecl(child, module));
		}
		return lines;
	}

	/**
		Writes absolute controller path `controller` for a route inside Rails
		module `module` (`""` at the top level).

		Rails prefixes the enclosing module to a controller unless it starts with
		`/`. Inside `namespace :admin`, `admin/posts` therefore prints as `posts`,
		and a controller outside the module prints as `/health`. Printing the
		absolute path unchanged would route to `Admin::Admin::PostsController`.
	**/
	public static function controllerRef(controller:String, module:String):String {
		if (module == "") {
			return controller;
		}
		var prefix = module + "/";
		return StringTools.startsWith(controller, prefix) ? controller.substr(prefix.length) : "/" + controller;
	}

	/**
		Writes a route target. A typed target is resolved through `controllerRef`.
		An `externalTo` literal is printed as written: it is copied from an
		existing `config/routes.rb` and keeps Rails' module-relative meaning.
	**/
	static function targetRef(target:RailsRouteTarget, module:String):String {
		return (target.external == true ? target.controller : controllerRef(target.controller, module)) + "#" + target.action;
	}

	/**
		The absolute `controller#action` Rails reports for a target inside
		`module`. The route manifest records this form for parity with
		`rails routes`, so an `externalTo` literal gets the module prefix here.
	**/
	public static function absoluteTarget(target:RailsRouteTarget, module:String):String {
		return (target.external == true ? joinModule(module, target.controller) : target.controller) + "#" + target.action;
	}

	/** The Rails module that children of a `namespace` or `scope module:` see. **/
	public static function childModule(decl:RailsRouteDecl, module:String):String {
		return switch (decl.kind) {
			case "namespace": joinModule(module, decl.name);
			case "scope": joinModule(module, decl.moduleName);
			case _: module;
		}
	}

	static function joinModule(module:String, child:String):String {
		return child == "" ? module : (module == "" ? child : module + "/" + child);
	}

	static function renderBlock(head:String, body:Array<String>):Array<String> {
		var lines = [head + " do"];
		for (line in body) {
			lines.push("  " + line);
		}
		lines.push("end");
		return lines;
	}

	static function rubySymbolLiteral(value:String):String {
		return ~/^[A-Za-z_][A-Za-z0-9_]*$/.match(value) ? ":" + value : reflaxe.ruby.ast.RubyStringLiteral.quote(value);
	}
}
#end
