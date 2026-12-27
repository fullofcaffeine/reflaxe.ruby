package rails.action_view;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.Type;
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
		`@:railsTemplateAst` method (see `rails.macros.ViewLocals`). No
		caller ascription is needed, and `(Template.of(View) : Template<Other>)` is a compile error
		unless `Other` has the same required fields with compatible types (see
		`rejectMismatchedAscription`). A typedef with the same fields is accepted;
		a subset, superset or unrelated structure is rejected.
	**/
	public static macro function of(view:Expr):Expr {
		#if macro
		var classType = ownedViewClass(view);
		var path = ownedTemplatePath(classType, view.pos, false);
		var named = macro rails.action_view.Template.named($v{path});
		var localsType = rails.macros.ViewLocals.contractOf(classType);
		if (localsType == null) {
			return named;
		}
		rejectMismatchedAscription(classType, localsType);
		return rails.macros.ViewLocals.bind(named, localsType, classType, "Template.of", view.pos);
		#else
		return macro null;
		#end
	}

	/**
		The template of a `<partial template=${...}>` tag: a view class, as
		`renderView` takes it, or a `Template` value.
	**/
	public static macro function ofView(template:Expr):Expr {
		#if macro
		return switch (Context.typeExpr(template).expr) {
			case TTypeExpr(_): macro rails.action_view.Template.of($template);
			case _: template;
		}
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
		The file must exist under `app/views` or `rails/app/views` in the
		project: between the source file and the compiler working directory, in
		that directory, or in the `ruby_output` Rails app. See
		`rails.macros.RailsViewRoots` for the rule and the RHX2015 warning.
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
		var expectedLocals = rails.macros.ViewLocals.expectedLocals("Template");
		if (expectedLocals == null || rails.macros.ViewLocals.isUnbound(expectedLocals)) {
			return;
		}
		if (!rails.macros.ViewLocals.sameContract(localsType, expectedLocals)) {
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
		rails.macros.RailsViewRoots.requireTemplate("Template.existing", path, normalizeRenderPath(path), pos);
	}

	static function normalizePathSlashes(path:String):String {
		return StringTools.replace(path == null ? "" : StringTools.trim(path), "\\", "/");
	}
	#end
}
