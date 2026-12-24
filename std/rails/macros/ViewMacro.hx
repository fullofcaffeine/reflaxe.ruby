package rails.macros;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.Type;
import reflaxe.macros.EditorRequest;
import reflaxe.macros.UserCode;
import reflaxe.ruby.naming.RubyNaming;
#else
import haxe.macro.Expr;
#end

class ViewMacro {
	public static macro function renderTemplate<TLocals>(controller:Expr, template:ExprOf<rails.action_view.Template<TLocals>>, locals:ExprOf<TLocals>):Expr {
		#if macro
		return UserCode.expand(() -> renderCall("renderTemplate", controller, template, locals));
		#else
		return macro null;
		#end
	}

	public static macro function renderTemplateWithLayout<TLocals>(controller:Expr, template:ExprOf<rails.action_view.Template<TLocals>>,
			locals:ExprOf<TLocals>, layout:ExprOf<rails.action_view.Layout>):Expr {
		#if macro
		return UserCode.expand(() -> renderCall("renderTemplateWithLayout", controller, template, locals, layout));
		#else
		return macro null;
		#end
	}

	public static macro function renderTemplateWithLayoutStatus<TLocals>(controller:Expr, template:ExprOf<rails.action_view.Template<TLocals>>,
			locals:ExprOf<TLocals>, layout:ExprOf<rails.action_view.Layout>, status:ExprOf<rails.action_controller.Status>):Expr {
		#if macro
		return UserCode.expand(() -> renderCall("renderTemplateWithLayoutStatus", controller, template, locals, layout, status));
		#else
		return macro null;
		#end
	}

	#if macro
	/** The expansion of `ControllerDsl.renderView`: the class of the view, not a `Template`, and the options in one object. **/
	public static function renderView(view:Expr, locals:Null<Expr>, options:Null<Expr>):Expr {
		if (EditorRequest.atCursor(view)) {
			return view;
		}
		if (EditorRequest.atCursor(options)) {
			return macro @:pos(options.pos) ($options : rails.macros.ViewMacro.RenderViewOptions);
		}
		return UserCode.expand(() -> {
			var layout:Null<Expr> = null;
			var status:Null<Expr> = null;
			switch (options == null ? EBlock([]) : options.expr) {
				case EConst(CIdent("null")) | EBlock([]):
				case EObjectDecl(fields):
					for (field in fields) {
						if (EditorRequest.atCursor(field.expr)) {
							return field.expr;
						}
						switch (field.field) {
							case "layout": layout = isClass(field.expr) ? macro @:pos(field.expr.pos) rails.action_view.Template.layout($e{field.expr}) : field.expr;
							case "status": status = field.expr;
							case other: Context.error('renderView unsupported option "$other". Use layout or status.', field.expr.pos);
						}
					}
				case _:
					Context.error("renderView options must be an object literal such as {status: Status.notFound}.", options.pos);
			}
			var template = isClass(view) ? macro @:pos(view.pos) rails.action_view.Template.of($view) : view;
			var given = locals == null || locals.expr.match(EConst(CIdent("null"))) ? {expr: EObjectDecl([]), pos: view.pos} : locals;
			return renderCall("renderView", macro this, template, given, layout, status);
		});
	}

	static function isClass(expr:Expr):Bool {
		return viewClass(expr) != null;
	}

	/** The class that `expr` names, or null when it is a value such as `Template.existing("page")`. **/
	public static function viewClass(expr:Expr):Null<ClassType> {
		return switch (expr.expr) {
			case EConst(CIdent(_)) | EField(_, _):
				switch (UserCode.typeExpr(expr).expr) {
					case TTypeExpr(TClassDecl(ref)): ref.get();
					case _: null;
				}
			case _: null;
		}
	}

	/** `controller.render({...})` for a template whose locals this macro has checked. `api` is the macro that the author wrote. **/
	static function renderCall(api:String, controller:Expr, template:Expr, locals:Expr, ?layout:Expr, ?status:Expr):Expr {
		if (EditorRequest.atCursor(locals)) {
			var type = Context.toComplexType(expectedLocals(api, template));
			return macro @:pos(locals.pos) ($locals : $type);
		}
		var options:Array<ObjectField> = [{field: "template", expr: macro $v{extractTemplatePath(template)}}];
		// `false` is the Rails way to render without a layout. `RenderLayout` accepts it.
		var withoutLayout = layout != null && layout.expr.match(EConst(CIdent("false")));
		var layoutPath = layout == null || withoutLayout ? null : extractLayoutPath(layout);
		locals = ViewLocals.objectLiteral(locals);
		var prefix = api == "renderView" ? "" : "ViewMacro.";
		// The three older macros share one name in their messages.
		var label = prefix == "" ? api : "ViewMacro.renderTemplate";
		validateLocalsObject(label, template, locals);
		validateLocalsType(prefix + api, label, template, locals, layoutPath == null ? null : layoutView(layout));
		options.push({field: "locals", expr: checkedRenderLocals(railsLocalsObject(locals))});
		if (layout != null) {
			options.push({field: "layout", expr: withoutLayout ? layout : macro $v{layoutPath}});
		}
		if (status != null) {
			options.push({field: "status", expr: status});
		}
		return macro $controller.render(${
			{expr: EObjectDecl(options), pos: Context.currentPos()}
		});
	}

	static function extractTemplatePath(template:Expr):String {
		return switch (unwrapTypedMarker(template).expr) {
			case ECall(callee, [path]):
				var calleeName = templateCalleeName(callee);
				switch (calleeName) {
					case "named", "external":
						var value = extractString(path, "Template.named/external expects a string literal path.");
						validateTemplatePath(value, path.pos, "Template." + calleeName);
						normalizeRenderPath(value);
					case "of":
						ownedTemplatePath(path, false);
					case "existing":
						var value = extractString(path, "Template.existing expects a string literal path.");
						validateTemplatePath(value, path.pos, "Template.existing");
						validateExternalTemplateExists(value, path.pos);
						normalizeRenderPath(value);
					case _:
						Context.error("ViewMacro.renderTemplate expects Template.of(...), Template.named(...), Template.existing(...), or Template.external(...) as the template argument.",
							template.pos);
						"";
				}
			case _:
				Context.error("ViewMacro.renderTemplate expects Template.of(...), Template.named(...), Template.existing(...), or Template.external(...) as the template argument.",
					template.pos);
				"";
		}
	}

	static function extractLayoutPath(layout:Expr):String {
		return switch (unwrapTypedMarker(layout).expr) {
			case ECall(callee, [view]) if (templateCalleeName(callee) == "layout"):
				ownedTemplatePath(view, true);
			case ECall(callee, [path]) if (templateCalleeName(callee) == "named" && layoutCalleeOwnerName(callee) == "Layout"):
				var value = extractString(path, "Layout.named expects a string literal path.");
				validateTemplatePath(value, path.pos, "Layout.named");
				normalizeLayoutPath(value);
			case _:
				Context.error("ViewMacro.renderTemplateWithLayout layout expects Template.layout(ViewClass) or Layout.named(\"path\").", layout.pos);
				"";
		}
	}

	/** The view class of `Template.layout(View)`, or null for a layout that only has a path. **/
	static function layoutView(layout:Expr):Null<ClassType> {
		return switch (unwrapTypedMarker(layout).expr) {
			case ECall(callee, [view]) if (templateCalleeName(callee) == "layout"):
				switch (Context.typeExpr(view).expr) {
					case TTypeExpr(TClassDecl(classRef)): classRef.get();
					case _: null;
				}
			case _: null;
		}
	}

	static function unwrapTypedMarker(expr:Expr):Expr {
		return switch (expr.expr) {
			case ECheckType(inner, _): unwrapTypedMarker(inner);
			case EParenthesis(inner): unwrapTypedMarker(inner);
			case _: expr;
		}
	}

	static function templateCalleeName(callee:Expr):Null<String> {
		return switch (callee.expr) {
			case EField(_, name): name;
			case _: null;
		}
	}

	static function layoutCalleeOwnerName(callee:Expr):Null<String> {
		return switch (callee.expr) {
			case EField(owner, _):
				switch (owner.expr) {
					case EConst(CIdent(name)): name;
					case EField(_, name): name;
					case _: null;
				}
			case _: null;
		}
	}

	static function ownedTemplatePath(view:Expr, layoutMode:Bool):String {
		var classType = switch (Context.typeExpr(view).expr) {
			case TTypeExpr(TClassDecl(classRef)):
				classRef.get();
			case _:
				Context.error(TemplateDiagnostics.notAViewClass("Template.of/layout"), view.pos);
				return "";
		}
		var path = metaStringParam(classType.meta, ":railsTemplate", 0);
		if (path == null) {
			Context.error(TemplateDiagnostics.missingTemplatePath("Template.of/layout", classType.name), view.pos);
			return "";
		}
		validateTemplatePath(path, view.pos, "@:railsTemplate");
		return layoutMode ? normalizeLayoutPath(path) : normalizeRenderPath(path);
	}

	static function validateLocalsObject(label:String, template:Expr, locals:Expr):Void {
		switch (locals.expr) {
			case EObjectDecl(fields):
				if (fields.length == 0 && !ViewLocals.acceptsNoLocals(template)) {
					Context.error(label + " locals must include at least one named local. Pass an object literal such as {todo: todo}.", locals.pos);
				}
			case _:
				Context.error(label + " locals must be an object literal so Rails local names are explicit.", locals.pos);
		}
	}

	static function expectedLocals(label:String, template:Expr):Type {
		return switch (UserCode.typeof(template)) {
			case TInst(classRef, [localsType]) if (classRef.get().pack.join(".") == "rails.action_view"
				&& classRef.get().name == "Template"):
				localsType;
			case _:
				Context.error(label + " template argument must be rails.action_view.Template<TLocals>.", template.pos);
		}
	}

	static function validateLocalsType(context:String, label:String, template:Expr, locals:Expr, ?layout:ClassType):Void {
		var expected = expectedLocals(label, template);
		var actual = UserCode.typeof(locals);
		if (!Context.unify(actual, expected)) {
			Context.error(TemplateDiagnostics.localsMismatch(label, expected, actual), locals.pos);
		}
		ViewLocals.checkUndeclaredLocals(context, expected, actual, locals.pos, layout);
	}

	static function railsLocalsObject(locals:Expr):Expr {
		return switch (locals.expr) {
			case EObjectDecl(fields):
				{
					expr: EObjectDecl([
						for (field in fields)
							{
								field: RubyNaming.toLocalName(field.field),
								expr: field.expr,
								quotes: field.quotes
							}
					]),
					pos: locals.pos
				};
			case _:
				locals;
		}
	}

	/**
		Wraps locals that `validateLocalsType` has checked against the
		template's `TLocals`.

		`RenderOptions.locals` is a `RenderLocals`, whose implicit conversion
		from an object is deprecated because a hand-written render has no
		template to check against. The macro has done that check, so it uses the
		private inline constructor (an identity: the compiler still sees the
		object literal and emits the same Rails locals hash).
	**/
	static function checkedRenderLocals(railsLocals:Expr):Expr {
		return macro @:privateAccess new rails.action_controller.RenderLocals($railsLocals);
	}

	static function extractString(expr:Expr, message:String):String {
		return switch (expr.expr) {
			case EConst(CString(value, _)): value;
			case _:
				Context.error(message, expr.pos);
				"";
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
		return switch (entries[0].params[index].expr) {
			case EConst(CString(value, _)): value;
			case _: null;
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
		RailsViewRoots.requireTemplate("Template.existing", path, normalizeRenderPath(path), pos);
	}

	static function normalizePathSlashes(path:String):String {
		return StringTools.replace(path == null ? "" : StringTools.trim(path), "\\", "/");
	}
	#end
}

/**
	The names that an editor offers for the options of `renderView`. `layout` can
	also be a view class or `false`, so only the macro checks its value.
**/
typedef RenderViewOptions = {
	?layout:rails.action_view.Layout,
	?status:rails.action_controller.Status
}
