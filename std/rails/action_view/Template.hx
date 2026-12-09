package rails.action_view;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.Type;
import sys.FileSystem;
#end

class Template<TLocals> {
	public final templatePath:String;
	public final isExternal:Bool;

	public function new(path:String, ?isExternal:Bool = false) {
		this.templatePath = path;
		this.isExternal = isExternal;
	}

	public static function named<TLocals>(path:String):Template<TLocals> {
		return new Template(path);
	}

	public static function external<TLocals>(path:String):Template<TLocals> {
		return new Template(path, true);
	}

	/**
		Build a template reference from a RailsHx-owned view class.

		Prefer this over `Template.named("...")` for HHX templates: renaming or
		deleting the Haxe view class now fails at compile time instead of becoming a
		stale Rails render string.

		The result is `Template<TLocals>`, where `TLocals` is read from the view's
		`@:railsTemplateAst` method (see `viewLocalsType`). No caller ascription is
		needed, and `(Template.of(View) : Template<Other>)` is a compile error
		unless `Other` has the same required fields with compatible types (see
		`rejectMismatchedAscription`). A typedef with the same fields is accepted;
		a subset, superset or unrelated structure is rejected.
	**/
	public static macro function of(view:Expr):Expr {
		#if macro
		var classType = ownedViewClass(view);
		var path = ownedTemplatePath(classType, view.pos, false);
		var named = macro rails.action_view.Template.named($v{path});
		var localsType = viewLocalsType(classType);
		if (localsType == null) {
			return named;
		}
		// Why a typed expression: `Template.named` is generic, so typing the
		// call leaves `TLocals` as an unbound monomorph. Unifying that
		// monomorph with the view's locals type binds it, and
		// `storeTypedExpr` hands the already-typed call back to the typer. The
		// call the Ruby compiler sees is the same `Template.named("path")` as
		// before; only its static type changes.
		var typed = Context.typeExpr(named);
		switch (typed.t) {
			case TInst(templateRef, [_]):
				if (!Context.unify(typed.t, TInst(templateRef, [localsType]))) {
					Context.error("Template.of could not bind the locals type of " + classType.name + ".", view.pos);
				}
			case _:
		}
		rejectMismatchedAscription(classType, localsType);
		return Context.storeTypedExpr(typed);
		#else
		return macro null;
		#end
	}

	/**
		Build a Rails layout name from a RailsHx-owned layout view class.
	**/
	public static macro function layout(view:Expr):ExprOf<Layout> {
		#if macro
		var path = ownedTemplatePath(ownedViewClass(view), view.pos, true);
		return macro rails.action_view.Layout.named($v{path});
		#else
		return macro null;
		#end
	}

	/**
		Compile-time checked reference to an existing Rails-owned ERB template.

		This is the preferred interop seam for legacy Rails partials/templates.
	**/
	public static macro function existing<TLocals>(path:ExprOf<String>):Expr {
		#if macro
		var value = extractString(path, "Template.existing expects a string literal path.");
		validateTemplatePath(value, path.pos, "Template.existing");
		validateExternalTemplateExists(value, path.pos);
		return macro rails.action_view.Template.external($v{normalizeRenderPath(value)});
		#else
		return macro null;
		#end
	}

	#if macro
	static function ownedViewClass(view:Expr):ClassType {
		return switch (Context.typeExpr(view).expr) {
			case TTypeExpr(TClassDecl(classRef)):
				classRef.get();
			case _:
				Context.error(rails.macros.TemplateDiagnostics.notAViewClass("Template.of/layout"), view.pos);
		}
	}

	static function ownedTemplatePath(classType:ClassType, pos:Position, layoutMode:Bool):String {
		var path = metaStringParam(classType.meta, ":railsTemplate", 0);
		if (path == null) {
			Context.error(rails.macros.TemplateDiagnostics.missingTemplatePath("Template.of/layout", classType.name), pos);
			return "";
		}
		validateTemplatePath(path, pos, "@:railsTemplate");
		return layoutMode ? normalizeLayoutPath(path) : normalizeRenderPath(path);
	}

	/**
		Locals contract of a RailsHx-owned view, read from the static method that
		`@:railsTemplateAst("method")` names. It follows the rule the Ruby
		compiler uses when it lowers that method to ERB:

		- one parameter named `locals`: its declared type is the locals object;
		- no parameters: the template reads no locals, so the contract is `{}`;
		- other parameters: each one is a Rails local of the same name, so the
		  contract is a structure with one field for each parameter.

		Returns `null` when no contract can be read: a view without
		`@:railsTemplateAst` (for example a raw ERB body), a missing method, or a
		signature that mixes `locals` with other parameters. `Template.of` then
		keeps its earlier behavior and the caller's ascription names the type.
	**/
	static function viewLocalsType(classType:ClassType):Null<Type> {
		var methodName = metaStringParam(classType.meta, ":railsTemplateAst", 0);
		if (methodName == null) {
			return null;
		}
		var method = Lambda.find(classType.statics.get(), field -> field.name == methodName);
		if (method == null) {
			return null;
		}
		// `follow` resolves the lazy field type only. It does not look inside
		// the function type, so a locals typedef keeps its name in diagnostics.
		var args = switch (Context.follow(method.type)) {
			case TFun(args, _): args;
			case _: return null;
		}
		if (args.length == 1 && args[0].name == "locals") {
			return args[0].t;
		}
		var fields:Array<Field> = [];
		for (arg in args) {
			var argType = arg.name == "locals" ? null : Context.toComplexType(arg.t);
			if (argType == null) {
				return null;
			}
			fields.push({
				name: arg.name,
				pos: method.pos,
				kind: FVar(argType),
				meta: arg.opt ? [{name: ":optional", pos: method.pos}] : []
			});
		}
		return Context.resolveType(TAnonymous(fields), method.pos);
	}

	/**
		Reject `(Template.of(View) : Template<Other>)` and
		`var t:Template<Other> = Template.of(View)` when `Other` is not the view's
		locals contract.

		Haxe alone does not do this. It compares the type parameters of a class
		invariantly, except for two structures: there it accepts
		`Template<{a, b}>` where `Template<{a}>` is expected. A caller could then
		ascribe a subset, pass only that subset, and get a Rails `NameError` when
		the partial reads the missing local. The macro therefore reads the type
		the call site expects and requires the two locals types to unify in both
		directions: the same required fields with compatible types. An optional
		field may be absent, and `Template<Dynamic>` stays an explicit opt-out.

		An expected type that is still an unbound type parameter, such as the
		`TLocals` of `TurboStreams.replace`, is left to the typer, which binds it
		to the view's locals type and then checks the locals argument.
	**/
	static function rejectMismatchedAscription(classType:ClassType, localsType:Type):Void {
		var expectedLocals = switch (Context.getExpectedType()) {
			case null: return;
			case expected:
				switch (Context.follow(expected)) {
					case TInst(_.get() => {pack: ["rails", "action_view"], name: "Template"}, [locals]): locals;
					case _: return;
				}
		}
		switch (Context.follow(expectedLocals)) {
			case TMono(_):
				return;
			case _:
		}
		if (!Context.unify(localsType, expectedLocals) || !Context.unify(expectedLocals, localsType)) {
			Context.error("Template.of("
				+ classType.name
				+ ") is Template<"
				+ haxe.macro.TypeTools.toString(localsType)
				+ ">, not Template<"
				+ haxe.macro.TypeTools.toString(expectedLocals)
				+ ">. The locals type comes from "
				+ classType.name
				+ "'s @:railsTemplateAst method. Remove the ascription or make it match.",
				Context.currentPos());
		}
	}

	static function metaStringParam(meta:Null<MetaAccess>, name:String, index:Int):Null<String> {
		if (meta == null) {
			return null;
		}
		var entries = meta.extract(name);
		if (entries.length == 0 || entries[0].params == null || entries[0].params.length <= index) {
			return null;
		}
		return extractString(entries[0].params[index], '@:railsTemplate expects a string literal path.');
	}

	static function extractString(expr:Expr, message:String):String {
		return switch (expr.expr) {
			case EConst(CString(value, _)): value;
			case _:
				Context.error(message, expr.pos);
				"";
		}
	}

	static function normalizeRenderPath(path:String):String {
		var normalized = normalizePathSlashes(path);
		if (StringTools.endsWith(normalized, ".html.erb")) {
			normalized = normalized.substr(0, normalized.length - ".html.erb".length);
		} else if (StringTools.endsWith(normalized, ".erb")) {
			normalized = normalized.substr(0, normalized.length - ".erb".length);
		}
		var segments = normalized.split("/");
		var last = segments.pop();
		if (last != null && StringTools.startsWith(last, "_")) {
			last = last.substr(1);
		}
		if (last != null) {
			segments.push(last);
		}
		return segments.join("/");
	}

	static function normalizeLayoutPath(path:String):String {
		var normalized = normalizeRenderPath(path);
		return StringTools.startsWith(normalized, "layouts/") ? normalized.substr("layouts/".length) : normalized;
	}

	static function validateTemplatePath(path:String, pos:Position, context:String):Void {
		var normalized = normalizePathSlashes(path);
		if (normalized == ""
			|| StringTools.startsWith(normalized, "/")
			|| normalized.indexOf("..") != -1
			|| normalized.indexOf("//") != -1
			|| path.indexOf("\\") != -1) {
			Context.error(context + " path must be a safe Rails template path relative to app/views.", pos);
		}
		for (segment in normalized.split("/")) {
			if (segment == "" || segment == "." || segment == "..") {
				Context.error(context + " path must not contain empty, '.', or '..' segments.", pos);
			}
		}
	}

	static function validateExternalTemplateExists(path:String, pos:Position):Void {
		var found = false;
		for (candidate in externalTemplateCandidates(path, pos)) {
			if (FileSystem.exists(candidate)) {
				found = true;
				break;
			}
		}
		if (!found) {
			Context.error("Template.existing could not find a Rails ERB template for `" + path + "` under app/views or rails/app/views.", pos);
		}
	}

	static function externalTemplateCandidates(path:String, pos:Position):Array<String> {
		var candidates:Array<String> = [];
		var normalized = normalizeRenderPath(path);
		var sourceDir = haxe.io.Path.directory(Context.getPosInfos(pos).file);
		for (root in railsViewRoots(sourceDir)) {
			var base = root + "/" + normalized;
			candidates.push(base + ".html.erb");
			candidates.push(base + ".erb");
			var slash = normalized.lastIndexOf("/");
			var dir = slash == -1 ? "" : normalized.substr(0, slash + 1);
			var name = slash == -1 ? normalized : normalized.substr(slash + 1);
			candidates.push(root + "/" + dir + "_" + name + ".html.erb");
			candidates.push(root + "/" + dir + "_" + name + ".erb");
		}
		return candidates;
	}

	static function railsViewRoots(sourceDir:String):Array<String> {
		var roots:Array<String> = [];
		var current = normalizePathSlashes(sourceDir);
		while (current != "" && current != ".") {
			var appViews = current + "/app/views";
			var railsAppViews = current + "/rails/app/views";
			if (FileSystem.exists(appViews) && FileSystem.isDirectory(appViews)) {
				roots.push(appViews);
			}
			if (FileSystem.exists(railsAppViews) && FileSystem.isDirectory(railsAppViews)) {
				roots.push(railsAppViews);
			}
			var parent = haxe.io.Path.directory(current);
			if (parent == current || parent == "") {
				break;
			}
			current = parent;
		}
		return roots;
	}

	static function normalizePathSlashes(path:String):String {
		return StringTools.replace(path == null ? "" : StringTools.trim(path), "\\", "/");
	}
	#end
}
