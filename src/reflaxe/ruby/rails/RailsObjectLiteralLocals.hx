package reflaxe.ruby.rails;

#if (macro || reflaxe_runtime)
import haxe.macro.Context;
import haxe.macro.Type;
import haxe.macro.TypedExprTools;
import rails.macros.ViewLocals;
import reflaxe.ruby.compiler.RubyFieldBodies;
import reflaxe.ruby.compiler.RubyIdentityCarrier;
import reflaxe.ruby.compiler.RubyMetadataLiterals;
import reflaxe.ruby.compiler.RubyStructureFieldAccess;
import reflaxe.ruby.compiler.RubyTypeSnapshots;
import reflaxe.ruby.naming.RubyNaming;

/** A view that reads structure locals: the first field read of each local, by its Rails name. **/
private typedef StructureReads = Map<String, String>;

private typedef LiteralLocal = {
	final message:String;
	final pos:haxe.macro.Expr.Position;
}

/**
	Reports an object literal that a render passes to a view which reads one of
	its fields.

	A structure type such as `{name:String}` accepts a model or another Ruby
	object, and it accepts an object literal. A view writes `locals.user.name`
	as the Rails method call `user.name`. That is right for every object, and it
	is the only shape that also reads an association or a computed method. A
	Haxe object literal is a Ruby Hash with String keys, so Rails raises
	NoMethodError for it.

	The view cannot tell the two apart, but the render call can: a literal
	written there is always a Hash. When the view also reads a field of that
	local on every render, the render cannot succeed, and the call is a compile
	error. Everything less certain compiles as before: a value from a variable
	or a function, a read in one branch or in a loop, and a read by ordinary
	Haxe code, which finds a Hash key.

	The check covers each typed render: `ViewMacro` and `MailerMacro` calls,
	`<partial>`, `<component>`, and `TurboStreams`. A template reference is a
	path in the typed program, so the views are found by path.
**/
class RailsObjectLiteralLocals {
	/** Checks every render of the program, and returns `types` unchanged. Called once per build. **/
	public static function checked(types:Array<ModuleType>):Array<ModuleType> {
		var classes = [
			for (moduleType in types)
				switch (moduleType) {
					case TClassDecl(RubyTypeSnapshots.classOf(_) => classType) if (!classType.isExtern):
						classType;
					case _:
						continue;
				}
		];
		var views = viewsByPath(classes);
		var failures:Array<LiteralLocal> = [];
		// Most applications pass models and scalars, so there is nothing to look for.
		if (Lambda.exists(views, formats -> formats.length > 0 && Lambda.foreach(formats, reads -> reads.iterator().hasNext()))) {
			for (classType in classes) {
				var fields = classType.fields.get().concat(classType.statics.get());
				if (classType.constructor != null) {
					fields.push(classType.constructor.get());
				}
				for (field in fields) {
					var body = field.expr();
					if (body != null) {
						checkRenders(body, views, failures);
					}
				}
			}
		}
		// `Context.error` stops the build, so it takes the last one: one compile shows them all.
		var last = failures.pop();
		for (failure in failures) {
			Context.reportError(failure.message, failure.pos);
		}
		if (last != null) {
			Context.error(last.message, last.pos);
		}
		return types;
	}

	/** Several views can share a path: the HTML and the text format of one mail. **/
	static function viewsByPath(classes:Array<ClassType>):Map<String, Array<StructureReads>> {
		var views:Map<String, Array<StructureReads>> = [];
		for (view in classes) {
			var path = RubyMetadataLiterals.metaStringParam(view.meta, ":railsTemplate", 0);
			if (path == null) {
				continue;
			}
			var reads:StructureReads = [];
			for (local in ViewLocals.fieldsReadOnEveryRender(view, (target, access) -> !RubyStructureFieldAccess.indexesHash(target, access),
				method -> RubyFieldBodies.functionOf(view, method, true))) {
				reads.set(RubyNaming.toLocalName(local.name), local.read);
			}
			var key = RailsArtifactPaths.normalizeRenderPath(path);
			var formats = views.get(key);
			if (formats == null) {
				views.set(key, [reads]);
			} else {
				formats.push(reads);
			}
		}
		return views;
	}

	static function checkRenders(expr:TypedExpr, views:Map<String, Array<StructureReads>>, failures:Array<LiteralLocal>):Void {
		switch (expr.expr) {
			// `Partial(template, locals)`, `TurboStreams.append(target, template, locals)`, ...
			case TCall(_, args):
				for (index in 1...args.length) {
					var path = referencePath(args[index - 1]);
					if (path != null) {
						checkLocals(path, args[index], views, failures);
					}
				}
			// `render({template: "path", locals: {...}})`, which the view and mailer macros write.
			case TObjectDecl(fields):
				var template = Lambda.find(fields, field -> field.name == "template");
				var locals = Lambda.find(fields, field -> field.name == "locals");
				var path = template == null ? null : RubyMetadataLiterals.typedStringLiteral(template.expr);
				if (path != null && locals != null) {
					checkLocals(path, locals.expr, views, failures);
				}
			case _:
		}
		TypedExprTools.iter(expr, child -> checkRenders(child, views, failures));
	}

	/** The path of a `Template.named(path)` or `Component.named(path, slot)` call, which `Template.of` and `Component.of` write. **/
	static function referencePath(expr:TypedExpr):Null<String> {
		return switch (RubyMetadataLiterals.unwrapTypedExpr(expr).expr) {
			case TCall({expr: TField(_, FStatic(RubyTypeSnapshots.classOf(_) => {pack: ["rails", "action_view"], name: "Template" | "Component"}, _))}, args)
				if (args.length > 0):
				RubyMetadataLiterals.typedStringLiteral(args[0]);
			case _: null;
		}
	}

	static function checkLocals(path:String, locals:TypedExpr, views:Map<String, Array<StructureReads>>, failures:Array<LiteralLocal>):Void {
		var renderPath = RailsArtifactPaths.normalizeRenderPath(path);
		var formats = views.get(renderPath);
		if (formats == null) {
			return;
		}
		// `RenderLocals` wraps the literal of a controller or mailer render.
		switch (RailsCallArgumentPlan.classifyLocals(RubyIdentityCarrier.value(locals) ?? locals)) {
			case RailsLocalsLiteral(fields):
				for (field in fields) {
					var value = RubyMetadataLiterals.unwrapTypedExpr(field.value);
					if (value.expr.match(TObjectDecl(_)) && Lambda.foreach(formats, reads -> reads.exists(field.rubyName))) {
						failures.push({
							message: RailsDiagnosticText.objectLiteralLocal(renderPath, field.rubyName, formats[0].get(field.rubyName)),
							pos: value.pos
						});
					}
				}
			case _:
		}
	}
}
#end
