package rails.macros;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.Type;
import haxe.macro.TypeTools;
import reflaxe.macros.EditorRequest;
import reflaxe.macros.TypeNames;
import reflaxe.macros.UserCode;
import reflaxe.ruby.naming.RubyNaming;
#else
import haxe.macro.Expr;
#end

#if macro
/** One part of a mail that `mailViews` builds. **/
private typedef MailPart = {
	final format:String;
	final template:Expr;
	final path:String;

	/** True when the view of the part reads a local with this name. **/
	final declares:String->Bool;
}
#end

class MailerMacro {
	#if macro
	public static function build():Null<Array<Field>> {
		return EditorRequest.declare(buildFields);
	}

	static function buildFields():Null<Array<Field>> {
		var fields = Context.getBuildFields();
		var local = Context.getLocalClass();
		if (local == null) {
			return fields;
		}
		var classType = local.get();
		var entries = classType.meta.extract(":railsMailerParams");
		if (entries.length == 0) {
			return fields;
		}
		if (entries.length > 1) {
			UserCode.fail("@:railsMailerParams may be declared only once per mailer.", entries[1].pos);
			return fields;
		}
		var entry = entries[0];
		if (entry.params == null || entry.params.length != 1) {
			UserCode.fail("@:railsMailerParams expects one params typedef, for example @:railsMailerParams(WelcomeMailerParams).", entry.pos);
			return fields;
		}

		var paramsType = resolveParamsTypedef(entry.params[0], classType);
		var paramsComplex = paramsComplexType(entry.params[0], classType);
		var selfType:ComplexType = TPath({
			pack: classType.pack,
			name: classType.name,
			params: [],
			sub: null
		});

		// This build macro turns one typed params typedef into the two Rails-facing
		// conveniences RailsHx users need: a checked `.with(...)` wrapper and
		// typed param tokens. Both are compiler facades; generated Ruby remains
		// ordinary ActionMailer `.with(key: value)` and `params[:key]` code.
		//
		// Their position is the metadata. With the position of the class, each
		// cursor in the class is inside them, and an editor asks for them only.
		addWithParamsStub(fields, paramsComplex, selfType, entry.params[0].pos);
		addParamTokenField(fields, paramsType, entry.params[0].pos);
		return fields;
	}
	#end

	public static macro function mailHtml<TLocals>(mailer:Expr, options:ExprOf<rails.action_mailer.MailOptions>,
			template:ExprOf<rails.action_view.Template<TLocals>>, locals:ExprOf<TLocals>):Expr {
		#if macro
		return UserCode.expand(() -> {
			var templatePath = extractTemplatePath(template);
			locals = ViewLocals.objectLiteral(locals);
			validateLocalsObject(template, locals);
			validateLocalsType(template, locals, "MailerMacro.mailHtml");
			var railsLocals = checkedMailRenderLocals(railsLocalsObject(locals));
			return macro $mailer.mail($options, function(format) {
				format.html(function() {
					$mailer.render({template: $v{templatePath}, locals: $railsLocals});
				});
			});
		});
		#else
		return macro null;
		#end
	}

	public static macro function mailText<TLocals>(mailer:Expr, options:ExprOf<rails.action_mailer.MailOptions>,
			template:ExprOf<rails.action_view.Template<TLocals>>, locals:ExprOf<TLocals>):Expr {
		#if macro
		return UserCode.expand(() -> {
			var templatePath = formatBlockRenderPath(extractTemplatePath(template), "text");
			locals = ViewLocals.objectLiteral(locals);
			validateLocalsObject(template, locals);
			validateLocalsType(template, locals, "MailerMacro.mailText");
			var railsLocals = checkedMailRenderLocals(railsLocalsObject(locals));
			return macro $mailer.mail($options, function(format) {
				format.text(function() {
					$mailer.render({template: $v{templatePath}, locals: $railsLocals});
				});
			});
		});
		#else
		return macro null;
		#end
	}

	public static macro function mailMultipart<THtmlLocals, TTextLocals>(mailer:Expr, options:ExprOf<rails.action_mailer.MailOptions>,
			htmlTemplate:ExprOf<rails.action_view.Template<THtmlLocals>>, htmlLocals:ExprOf<THtmlLocals>,
			textTemplate:ExprOf<rails.action_view.Template<TTextLocals>>, textLocals:ExprOf<TTextLocals>):Expr {
		#if macro
		return UserCode.expand(() -> {
			var htmlTemplatePath = extractTemplatePath(htmlTemplate);
			var textTemplatePath = formatBlockRenderPath(extractTemplatePath(textTemplate), "text");
			htmlLocals = ViewLocals.objectLiteral(htmlLocals);
			textLocals = ViewLocals.objectLiteral(textLocals);
			validateLocalsObject(htmlTemplate, htmlLocals);
			validateLocalsObject(textTemplate, textLocals);
			validateLocalsType(htmlTemplate, htmlLocals, "MailerMacro.mailMultipart html");
			validateLocalsType(textTemplate, textLocals, "MailerMacro.mailMultipart text");
			var railsHtmlLocals = checkedMailRenderLocals(railsLocalsObject(htmlLocals));
			var railsTextLocals = checkedMailRenderLocals(railsLocalsObject(textLocals));
			return macro $mailer.mail($options, function(format) {
				format.html(function() {
					$mailer.render({template: $v{htmlTemplatePath}, locals: $railsHtmlLocals});
				});
				format.text(function() {
					$mailer.render({template: $v{textTemplatePath}, locals: $railsTextLocals});
				});
			});
		});
		#else
		return macro null;
		#end
	}

	#if macro
	/**
		The expansion of `MailerDsl.mailViews`. The locals of both parts are one
		object, so a value such as `user.roleLabel()` is evaluated once.
	**/
	public static function mailViewClasses(options:Expr, views:Null<Expr>, locals:Null<Expr>):Expr {
		var unfinished = EditorRequest.unfinishedCall(views, "views:Expr", [
			macro @:pos(options.pos) ($options : rails.action_mailer.MailOptions),
			macro(null : rails.action_mailer.MessageDelivery)
		]);
		if (unfinished != null) {
			return unfinished;
		}
		if (EditorRequest.active()) {
			return unfinishedMail(options, views, locals);
		}
		return UserCode.expand(() -> {
			var given = locals == null || locals.expr.match(EConst(CIdent("null"))) ? macro {} : locals;
			var values = switch (ViewLocals.objectLiteral(given)) {
				case {expr: EObjectDecl(fields)}: fields;
				case _: Context.error("mailViews locals must be an object literal, for example {name: user.name}.", given.pos);
			}
			var parts = switch (views.expr) {
				case EObjectDecl(fields) if (fields.length > 0): [for (field in fields) mailPart(field)];
				case _: Context.error("mailViews expects the view class of each part, for example {html: WelcomeHtmlView, text: WelcomeTextView}.", views.pos);
			}
			var unused = [
				for (value in values)
					if (!Lambda.exists(parts, part -> part.declares(value.field))) value.field
			];
			if (unused.length > 0) {
				Context.error(TemplateDiagnostics.undeclaredLocals("mailViews", unused), given.pos);
			}
			// One part reads the literal itself. Two parts share one object, which the
			// block of `mail` makes first. A local of the author can have the name `format`.
			var shared = parts.length > 1 && values.length > 0;
			var formatName = UserCode.mentions(given, "format") ? "mailFormat" : "format";
			var all:Expr = {expr: EObjectDecl(values), pos: given.pos};
			var body = shared ? [macro var viewLocals = $all] : [];
			for (part in parts) {
				var passed = values.filter(value -> part.declares(value.field));
				var literal:Expr = {expr: EObjectDecl(passed), pos: given.pos};
				validateLocalsType(part.template, literal, "mailViews " + part.format);
				var railsLocals = checkedMailRenderLocals(railsLocalsObject(!shared ? literal : {
					expr: EObjectDecl([
						for (value in passed)
							{field: value.field, quotes: value.quotes, expr: {expr: EField(macro viewLocals, value.field), pos: value.expr.pos}}
					]),
					pos: given.pos
				}));
				var format = part.format;
				body.push(macro $i{formatName}.$format(function() {
					this.render({template: $v{part.path}, locals: $railsLocals});
				}));
			}
			return macro this.mail($options, function($formatName) $b{body});
		});
	}

	/**
		`mailViews` for an editor: each argument with its type, and no rule. The
		locals of the views that are there have the names that the user can write.
	**/
	static function unfinishedMail(options:Expr, views:Expr, locals:Null<Expr>):Expr {
		var typed:Array<Expr> = [macro @:pos(options.pos) ($options : rails.action_mailer.MailOptions)];
		var declared:Array<ClassField> = [];
		switch (views.expr) {
			case EObjectDecl(fields):
				for (field in fields) {
					typed.push(field.expr);
					declared = declared.concat(viewLocals(field.expr).filter(local -> !Lambda.exists(declared, known -> known.name == local.name)));
				}
			case _:
				typed.push(macro @:pos(views.pos) ($views : rails.macros.MailerMacro.MailViews));
		}
		if (locals != null) {
			var names = EditorRequest.unfinishedObject(declared);
			typed.push(macro @:pos(locals.pos) ($locals : $names));
		}
		typed.push(macro(null : rails.action_mailer.MessageDelivery));
		return macro $b{typed};
	}

	/** The locals of the view class that `view` names. Empty while the user is writing the name. **/
	static function viewLocals(view:Expr):Array<ClassField> {
		if (EditorRequest.atCursor(view)) {
			return [];
		}
		var template = try Context.follow(Context.typeof(macro rails.action_view.Template.of($view))) catch (_:haxe.macro.Expr.Error) null;
		return switch (template) {
			case TInst(_, [Context.follow(_) => TAnonymous(_.get().fields => fields)]): fields;
			case _: [];
		}
	}

	/** One entry of the `views` of `mailViews`: `html: WelcomeHtmlView`. **/
	static function mailPart(field:ObjectField):MailPart {
		var format = field.field;
		if (format != "html" && format != "text") {
			Context.error("mailViews has no part \"" + format + "\". Use html or text.", field.expr.pos);
		}
		var view = ViewMacro.viewClass(field.expr);
		var template = view == null ? field.expr : macro @:pos(field.expr.pos) rails.action_view.Template.of($e{field.expr});
		var path = extractTemplatePath(template);
		if (view != null) {
			// Rails looks for the file of the part: `welcome.text.erb` for a text part.
			var file = metaStringParam(view.meta, ":railsTemplate", 0);
			var isText = StringTools.endsWith(file, ".text.erb");
			if (isText != (format == "text")) {
				Context.error("mailViews "
					+ format
					+ " part: "
					+ view.name
					+ " has @:railsTemplate(\""
					+ file
					+ "\"), which is "
					+ (isText ? "a text" : "an HTML")
					+ " template. Rails finds no template for this part when it builds the mail. "
					+ (isText ? "Pass this view as text." : "Give the view a path that ends with .text.erb."),
					field.expr.pos);
			}
		}
		var declared = switch (Context.follow(UserCode.typeof(template))) {
			case TInst(_, [Context.follow(_) => TAnonymous(_.get().fields => fields)]): [for (local in fields) local.name];
			case _: null;
		}
		return {
			format: format,
			template: template,
			path: format == "text" ? formatBlockRenderPath(path, "text") : path,
			declares: name -> declared == null || declared.contains(name)
		};
	}

	static function addWithParamsStub(fields:Array<Field>, paramsType:ComplexType, selfType:ComplexType, pos:Position):Void {
		if (hasField(fields, "withParams")) {
			return;
		}
		fields.push({
			name: "withParams",
			access: [APublic, AStatic],
			kind: FFun({
				args: [{name: "params", type: paramsType}],
				ret: selfType,
				expr: macro return cast null
			}),
			meta: [
				{name: ":native", params: [macro "with"], pos: pos},
				{name: ":rubyKwargs", params: [], pos: pos},
				{name: ":rubyExternStub", params: [], pos: pos}
			],
			pos: pos
		});
	}

	static function addParamTokenField(fields:Array<Field>, paramsType:Type, pos:Position):Void {
		if (hasField(fields, "p")) {
			return;
		}
		var paramsFields = typedParamsFields(paramsType, pos);
		if (paramsFields.length == 0) {
			UserCode.fail("@:railsMailerParams typedef must declare at least one params field.", pos);
			return;
		}
		var objectFields:Array<Field> = [];
		var values:Array<ObjectField> = [];
		for (field in paramsFields) {
			var valueType = TypeTools.toComplexType(field.type);
			objectFields.push({
				name: field.name,
				access: [],
				kind: FVar(TPath({
					pack: ["rails", "action_mailer"],
					name: "MailParam",
					params: [TPType(valueType)],
					sub: null
				}), null),
				pos: field.pos
			});
			values.push({
				field: field.name,
				expr: macro rails.action_mailer.MailParam.named($v{RubyNaming.toLocalName(field.name)}),
				quotes: null
			});
		}
		fields.push({
			name: "p",
			access: [APublic, AStatic, AFinal],
			kind: FVar(TAnonymous(objectFields), {expr: EObjectDecl(values), pos: pos}),
			meta: [{name: ":rubyExternStub", params: [], pos: pos}],
			pos: pos
		});
	}

	static function hasField(fields:Array<Field>, name:String):Bool {
		for (field in fields) {
			if (field.name == name) {
				return true;
			}
		}
		return false;
	}

	static function typedParamsFields(paramsType:Type, pos:Position):Array<ClassField> {
		return switch (TypeTools.follow(paramsType)) {
			case TAnonymous(anonRef):
				anonRef.get().fields;
			case _:
				UserCode.fail("@:railsMailerParams expects a typedef or anonymous object type.", pos);
				[];
		}
	}

	static function resolveParamsTypedef(expr:Expr, owner:ClassType):Type {
		var candidates = typeNameCandidates(expr, owner);
		for (candidate in candidates) {
			var type = TypeNames.find(candidate);
			if (type != null) {
				return type;
			}
		}
		UserCode.fail("@:railsMailerParams could not resolve params typedef `" + typeNameForError(expr) + "`.", expr.pos);
		return Context.getType("Dynamic");
	}

	static function paramsComplexType(expr:Expr, owner:ClassType):ComplexType {
		return switch (typePathParts(expr)) {
			case null:
				UserCode.fail("@:railsMailerParams expects a type path, not an arbitrary expression.", expr.pos);
				macro :Dynamic;
			case parts:
				var name = parts.pop();
				if (name == null) {
					UserCode.fail("@:railsMailerParams expects a non-empty type path.", expr.pos);
					macro :Dynamic;
				} else if (parts.length == 0) {
					TPath({
						pack: [],
						name: name,
						params: [],
						sub: null
					});
				} else {
					TPath({
						pack: parts,
						name: name,
						params: [],
						sub: null
					});
				}
		}
	}

	static function typeNameCandidates(expr:Expr, owner:ClassType):Array<String> {
		return switch (typePathParts(expr)) {
			case null: [];
			case parts:
				var explicit = parts.join(".");
				if (parts.length == 1 && owner.pack.length > 0) {
					[owner.pack.concat(parts).join("."), explicit];
				} else {
					[explicit];
				}
		}
	}

	static function typePathParts(expr:Expr):Null<Array<String>> {
		return switch (expr.expr) {
			case EConst(CIdent(name)):
				[name];
			case EField(target, name):
				var targetParts = typePathParts(target);
				targetParts == null ? null : targetParts.concat([name]);
			case EParenthesis(inner) | ECheckType(inner, _):
				typePathParts(inner);
			case _:
				null;
		}
	}

	static function typeNameForError(expr:Expr):String {
		return switch (typePathParts(expr)) {
			case null: "<invalid>";
			case parts: parts.join(".");
		}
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
						ownedTemplatePath(path);
					case "existing":
						var value = extractString(path, "Template.existing expects a string literal path.");
						validateTemplatePath(value, path.pos, "Template.existing");
						validateExternalTemplateExists(value, path.pos);
						normalizeRenderPath(value);
					case _:
						Context.error("MailerMacro expects Template.of(...), Template.named(...), Template.existing(...), or Template.external(...) as the template argument.",
							template.pos);
						"";
				}
			case _:
				Context.error("MailerMacro expects Template.of(...), Template.named(...), Template.existing(...), or Template.external(...) as the template argument.",
					template.pos);
				"";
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

	static function ownedTemplatePath(view:Expr):String {
		var classType = switch (Context.typeExpr(view).expr) {
			case TTypeExpr(TClassDecl(classRef)):
				classRef.get();
			case _:
				Context.error(TemplateDiagnostics.notAViewClass("Template.of"), view.pos);
				return "";
		}
		var path = metaStringParam(classType.meta, ":railsTemplate", 0);
		if (path == null) {
			Context.error(TemplateDiagnostics.missingTemplatePath("Template.of", classType.name), view.pos);
			return "";
		}
		validateTemplatePath(path, view.pos, "@:railsTemplate");
		return normalizeRenderPath(path);
	}

	static function validateLocalsObject(template:Expr, locals:Expr):Void {
		if (localsFields(locals).length == 0 && !ViewLocals.acceptsNoLocals(template)) {
			Context.error("MailerMacro locals must include at least one typed field. Pass an object literal such as {user: user}.", locals.pos);
		}
	}

	static function validateLocalsType(template:Expr, locals:Expr, context:String):Void {
		var expected = switch (UserCode.typeof(template)) {
			case TInst(classRef, [localsType]) if (classRef.get().pack.join(".") == "rails.action_view"
				&& classRef.get().name == "Template"):
				localsType;
			case _:
				Context.error(context + " template argument must be rails.action_view.Template<TLocals>.", template.pos);
				return;
		}
		var actual = UserCode.typeof(locals);
		if (!Context.unify(actual, expected)) {
			Context.error(TemplateDiagnostics.localsMismatch(context, expected, actual), locals.pos);
		}
		ViewLocals.checkUndeclaredLocals(context, expected, actual, locals.pos);
	}

	/**
		Wraps locals that `validateLocalsType` has checked against the
		template's `TLocals`.

		`MailRenderOptions.locals` is a `MailRenderLocals`, whose implicit
		conversion from an object is deprecated because a hand-written render
		has no template to check against. The macro has done that check, so it
		uses the private inline constructor (an identity: the compiler still
		sees the object literal and emits the same Rails locals hash).
	**/
	static function checkedMailRenderLocals(railsLocals:Expr):Expr {
		return macro @:privateAccess new rails.action_mailer.MailRenderLocals($railsLocals);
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
				// A typed value, such as a `var locals:WelcomeEmailLocals = {...}`
				// that both formats share. A Haxe object is a Ruby Hash with the Haxe
				// field names as String keys, and Rails needs Symbol keys with Rails
				// local names (`product_name`), so the macro reads each field. For a
				// local object literal, Haxe's inline-constructor pass then splits the
				// object into one local for each field, and the mailer starts with
				// `locals_name = name` copies. They are correct but visible
				// (haxe_ruby-xq5l.20). The macro receives only the identifier, not the
				// literal, so it cannot keep the object whole; an object literal written
				// at the call takes the branch above and emits the Hash directly.
				{
					expr: EObjectDecl([
						for (field in localsFields(locals))
							{
								field: RubyNaming.toLocalName(field),
								expr: {expr: EField(locals, field), pos: locals.pos},
								quotes: null
							}
					]),
					pos: locals.pos
				};
		}
	}

	static function localsFields(locals:Expr):Array<String> {
		return switch (locals.expr) {
			case EObjectDecl(fields):
				[for (field in fields) field.field];
			case _:
				switch (TypeTools.follow(UserCode.typeof(locals))) {
					case TAnonymous(anonRef):
						[for (field in anonRef.get().fields) field.name];
					case _:
						Context.error("MailerMacro locals must be an object literal or a typed anonymous-object/typedef value.", locals.pos);
						[];
				}
		}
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

	/**
		The template name for `render(template: ...)` inside a `format.<format>`
		block of `mail`.

		A text template is the file `welcome.text.erb`, and its render path is
		`.../welcome.text`. Inside `format.text`, Rails already looks for the
		`text` format and adds it to the name: `template: ".../welcome.text"`
		makes Rails search for `welcome.text.text.erb` and raise
		`ActionView::MissingTemplate`. So the format suffix is removed here.
	**/
	static function formatBlockRenderPath(renderPath:String, format:String):String {
		var suffix = "." + format;
		return StringTools.endsWith(renderPath, suffix) ? renderPath.substr(0, renderPath.length - suffix.length) : renderPath;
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

/** The names that an editor offers for the views of `mailViews`. The macro checks the values. **/
typedef MailViews = {
	?html:Class<{}>,
	?text:Class<{}>
}
