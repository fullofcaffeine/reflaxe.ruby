package rails.macros;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.Type;
import reflaxe.macros.UserCode;
import reflaxe.ruby.naming.RubyNaming;
#else
import haxe.macro.Expr;
#end

class ViewMacro {
	public static macro function renderTemplate<TLocals>(controller:Expr, template:ExprOf<rails.action_view.Template<TLocals>>, locals:ExprOf<TLocals>):Expr {
		#if macro
		return UserCode.expand(() -> {
			var templatePath = extractTemplatePath(template);
			locals = ViewLocals.objectLiteral(locals);
			validateLocalsObject(template, locals);
			validateLocalsType("ViewMacro.renderTemplate", template, locals);
			var railsLocals = checkedRenderLocals(railsLocalsObject(locals));
			return macro $controller.render({template: $v{templatePath}, locals: $railsLocals});
		});
		#else
		return macro null;
		#end
	}

	public static macro function renderTemplateWithLayout<TLocals>(controller:Expr, template:ExprOf<rails.action_view.Template<TLocals>>,
			locals:ExprOf<TLocals>, layout:ExprOf<rails.action_view.Layout>):Expr {
		#if macro
		return UserCode.expand(() -> {
			var templatePath = extractTemplatePath(template);
			var layoutPath = extractLayoutPath(layout);
			locals = ViewLocals.objectLiteral(locals);
			validateLocalsObject(template, locals);
			validateLocalsType("ViewMacro.renderTemplateWithLayout", template, locals, layoutView(layout));
			var railsLocals = checkedRenderLocals(railsLocalsObject(locals));
			return macro $controller.render({template: $v{templatePath}, locals: $railsLocals, layout: $v{layoutPath}});
		});
		#else
		return macro null;
		#end
	}

	public static macro function renderTemplateWithLayoutStatus<TLocals>(controller:Expr, template:ExprOf<rails.action_view.Template<TLocals>>,
			locals:ExprOf<TLocals>, layout:ExprOf<rails.action_view.Layout>, status:ExprOf<rails.action_controller.Status>):Expr {
		#if macro
		return UserCode.expand(() -> {
			var templatePath = extractTemplatePath(template);
			var layoutPath = extractLayoutPath(layout);
			locals = ViewLocals.objectLiteral(locals);
			validateLocalsObject(template, locals);
			validateLocalsType("ViewMacro.renderTemplateWithLayoutStatus", template, locals, layoutView(layout));
			var railsLocals = checkedRenderLocals(railsLocalsObject(locals));
			return macro $controller.render({
				template: $v{templatePath},
				locals: $railsLocals,
				layout: $v{layoutPath},
				status: $status
			});
		});
		#else
		return macro null;
		#end
	}

	#if macro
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

	static function validateLocalsObject(template:Expr, locals:Expr):Void {
		switch (locals.expr) {
			case EObjectDecl(fields):
				if (fields.length == 0 && !ViewLocals.acceptsNoLocals(template)) {
					Context.error("ViewMacro.renderTemplate locals must include at least one named local. Pass an object literal such as {todo: todo}.",
						locals.pos);
				}
			case _:
				Context.error("ViewMacro.renderTemplate locals must be an object literal so Rails local names are explicit.", locals.pos);
		}
	}

	static function validateLocalsType(context:String, template:Expr, locals:Expr, ?layout:ClassType):Void {
		var expected = switch (UserCode.typeof(template)) {
			case TInst(classRef, [localsType]) if (classRef.get().pack.join(".") == "rails.action_view"
				&& classRef.get().name == "Template"):
				localsType;
			case _:
				Context.error("ViewMacro.renderTemplate template argument must be rails.action_view.Template<TLocals>.", template.pos);
				return;
		}
		var actual = UserCode.typeof(locals);
		if (!Context.unify(actual, expected)) {
			Context.error(TemplateDiagnostics.localsMismatch("ViewMacro.renderTemplate", expected, actual), locals.pos);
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
