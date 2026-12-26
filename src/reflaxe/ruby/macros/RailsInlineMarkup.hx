package reflaxe.ruby.macros;

#if macro
import haxe.macro.CompilationServer;
import haxe.macro.Compiler;
import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.Type;
import rails.macros.RailsDiagnosticCodes;
import reflaxe.macros.EditorRequest;
import reflaxe.macros.TypingWarnings;
import reflaxe.macros.StaticStrings;
import reflaxe.macros.UserCode;
import reflaxe.ruby.compiler.RubyStageTimes;
import reflaxe.ruby.rails.RailsFormInputs;
import reflaxe.ruby.rails.RailsTemplateLiteralText;

/**
	Rewrites Haxe inline markup (`return <div>...</div>`) in Rails template
	classes into the typed `rails.action_view.HtmlNode` AST consumed by
	`@:railsTemplateAst(...)`.

	This mirrors the haxe.elixir.codex HXX/HEEx architecture: app code gets
	xml/html-like Haxe syntax with `${...}` splices, while the backend receives a
	typed compile-time AST and emits normal Rails ERB.
**/
class RailsInlineMarkup {
	public static function enable():Void {
		if (Context.defined("rails_hxx_no_inline_markup")) {
			return;
		}
		Compiler.addGlobalMetadata("", "@:build(reflaxe.ruby.macros.RailsInlineMarkup.build())", true, true, false);
		retypeViewOfEditorRequest();
	}

	/** The metadata of `shouldProcessLocalType`, as source text. **/
	static final MARKUP_METADATA = ~/@:?(railsTemplate|railsDomTargets|rails_hxx_inline_markup)\b/;

	/**
		Makes a compile server type the view of an editor request again.

		When the server has the file of the request from an earlier compile, Haxe
		4.3 types only the function at the cursor, from the parsed source. It runs
		no build macro for that, so the markup is still there and the request
		fails with "Markup literals must be processed by a macro". A file that the
		cache does not have goes the normal way. The next compile types the view
		again, as it does after an edit.
	**/
	static function retypeViewOfEditorRequest():Void {
		var cursor = Compiler.getDisplayPos();
		if (cursor == null || cursor.pos < 0 || !sys.FileSystem.exists(cursor.file)) {
			return;
		}
		if (MARKUP_METADATA.match(sys.io.File.getContent(cursor.file))) {
			CompilationServer.invalidateFiles([cursor.file]);
		}
	}

	/** `-D reflaxe_ruby_stage_times` times this macro as its own section; without the define this is a plain call. **/
	public static macro function build():Null<Array<Field>> {
		return RubyStageTimes.measure(RubyStageSection.RailsInlineMarkupBuild, () -> EditorRequest.declare(buildFields));
	}

	/**
		Null keeps the fields of the type as they are. The macro runs on every
		type, and reading the fields and returning them would convert every
		declaration and body of the program twice for nothing.
	**/
	static function buildFields():Null<Array<Field>> {
		if (!shouldProcessLocalType()) {
			return null;
		}
		var fields = Context.getBuildFields();
		for (field in fields) {
			rewriteField(field);
		}
		declareRenderMethod(fields);
		EditorRequest.check(() -> validateDeclaredDomTargets(fields));
		return fields;
	}

	/**
		A `@:railsTemplate("path")` class with a static `render` method is a typed
		view, so it does not have to say `@:railsTemplateAst("render")` too. This
		adds the metadata that the compiler and the other macros read.

		A class with a second argument (a source file) or with a static `body`,
		`erb` or `template` field has another source, and it stays as it is.
	**/
	static function declareRenderMethod(fields:Array<Field>):Void {
		var meta = Context.getLocalClass().get().meta;
		var template = meta.extract(":railsTemplate")[0];
		if (template == null || template.params == null || template.params.length != 1 || meta.has(":railsTemplateAst")) {
			return;
		}
		var statics = fields.filter(field -> field.access != null && field.access.contains(AStatic));
		if (Lambda.exists(statics, field -> ["body", "erb", "template"].contains(field.name))) {
			return;
		}
		var render = Lambda.find(statics, field -> field.name == "render");
		if (render != null && render.kind.match(FFun(_))) {
			meta.add(":railsTemplateAst", [macro "render"], template.pos);
		}
	}

	/**
		Proves each `@:railsDomTargets(...)` token is a static `id` in this HHX
		view. The proof lives beside inline-markup rewriting because this is the
		one phase that owns the complete structural `HtmlNode` expression before
		the Ruby compiler renders it to ERB.

		Targets must be compile-time strings (literals or static final/inline
		constants). Dynamic ids cannot establish that a Turbo update has a stable
		DOM receiver, so they fail closed instead of becoming a best-effort scan.
	**/
	static function validateDeclaredDomTargets(fields:Array<Field>):Void {
		var localClassRef = Context.getLocalClass();
		if (localClassRef == null) {
			return;
		}
		var cls = localClassRef.get();
		var entries = cls.meta.extract(":railsDomTargets");
		if (entries.length == 0) {
			return;
		}
		if (!cls.meta.has(":railsTemplateAst")) {
			UserCode.fail("@:railsDomTargets requires a RailsHx-owned @:railsTemplateAst view.", cls.pos);
		}
		var astMethod = railsTemplateAstMethod(cls);
		var astField = fields.filter(field -> field.name == astMethod);
		if (astField.length != 1) {
			UserCode.fail('@:railsDomTargets could not find the @:railsTemplateAst method "$astMethod".', cls.pos);
		}
		var actual = collectStaticDomIds(astField);
		for (entry in entries) {
			if (entry.params == null || entry.params.length == 0) {
				UserCode.fail("@:railsDomTargets expects at least one static DOM id token.", entry.pos);
			}
			for (targetExpr in entry.params) {
				var target = staticString(targetExpr);
				if (target == null) {
					UserCode.fail("@:railsDomTargets values must be compile-time String tokens.", targetExpr.pos);
				}
				if (actual.indexOf(target) == -1) {
					UserCode.fail('@:railsDomTargets could not find static id="$target" in this HHX view.', targetExpr.pos);
				}
			}
		}
	}

	static function collectStaticDomIds(fields:Array<Field>):Array<String> {
		var ids:Array<String> = [];
		for (field in fields) {
			switch (field.kind) {
				case FFun(fn) if (fn.expr != null):
					collectStaticDomIdsFromExpr(fn.expr, ids);
				case FVar(_, expr) | FProp(_, _, _, expr) if (expr != null):
					collectStaticDomIdsFromExpr(expr, ids);
				case _:
			}
		}
		return ids;
	}

	static function collectStaticDomIdsFromExpr(expr:Expr, ids:Array<String>):Void {
		switch (expr.expr) {
			case ECall(callee, [_, attrs, _]) if (fieldName(callee) == "Element"):
				collectIdAttrs(attrs, ids);
			case ECall(callee, [id, _, _]) if (fieldName(callee) == "TurboFrame"):
				addStaticId(id, ids);
			case _:
		}
		haxe.macro.ExprTools.iter(expr, child -> collectStaticDomIdsFromExpr(child, ids));
	}

	static function collectIdAttrs(attrs:Expr, ids:Array<String>):Void {
		switch (attrs.expr) {
			case EArrayDecl(values):
				for (attr in values) {
					switch (attr.expr) {
						case ECall(callee, [name, value]) if (fieldName(callee) == "Static" || fieldName(callee) == "Expr"):
							if (literalString(name) == "id") {
								addStaticId(value, ids);
							}
						case _:
					}
				}
			case _:
		}
	}

	static function addStaticId(expr:Expr, ids:Array<String>):Void {
		var value = staticString(expr);
		if (value != null && ids.indexOf(value) == -1) {
			ids.push(value);
		}
	}

	static function fieldName(expr:Expr):Null<String> {
		return switch (expr.expr) {
			case EField(_, name): name;
			case _: null;
		}
	}

	static function literalString(expr:Expr):Null<String> {
		return switch (expr.expr) {
			case EConst(CString(value, _)): value;
			case _: null;
		}
	}

	static function staticString(expr:Expr):Null<String> {
		return literalString(expr) ?? StaticStrings.ofCode(expr);
	}

	static function railsTemplateAstMethod(cls:ClassType):String {
		var entries = cls.meta.extract(":railsTemplateAst");
		if (entries.length != 1 || entries[0].params == null || entries[0].params.length != 1) {
			UserCode.fail("@:railsDomTargets requires exactly one @:railsTemplateAst(\"method\") declaration.", cls.pos);
		}
		var method = literalString(entries[0].params[0]);
		if (method == null || method == "") {
			UserCode.fail("@:railsDomTargets requires a literal @:railsTemplateAst method name.", entries[0].pos);
		}
		return method;
	}

	static function shouldProcessLocalType():Bool {
		var localClassRef = Context.getLocalClass();
		if (localClassRef == null) {
			return false;
		}
		var cls = localClassRef.get();
		if (cls == null || cls.meta == null) {
			return false;
		}
		var declaresTargets = cls.meta.has(":railsDomTargets");
		var disabled = Context.defined("rails_hxx_no_inline_markup")
			|| cls.meta.has(":rails_hxx_no_inline_markup")
			|| cls.meta.has("rails_hxx_no_inline_markup");
		if (declaresTargets && disabled) {
			UserCode.fail("@:railsDomTargets cannot run when Rails HHX inline-markup rewriting is disabled.", cls.pos);
		}
		if (disabled) {
			return false;
		}
		return declaresTargets
			|| cls.meta.has(":railsTemplate")
			|| cls.meta.has("railsTemplate")
			|| cls.meta.has(":rails_hxx_inline_markup")
			|| cls.meta.has("rails_hxx_inline_markup");
	}

	static function rewriteField(field:Field):Void {
		if (field == null) {
			return;
		}
		switch (field.kind) {
			case FFun(fn):
				if (fn != null && fn.expr != null) {
					fn.expr = rewriteExpr(fn.expr);
				}
			case FVar(t, e):
				if (e != null) {
					field.kind = FVar(t, rewriteExpr(e));
				}
			case FProp(get, set, t, e):
				if (e != null) {
					field.kind = FProp(get, set, t, rewriteExpr(e));
				}
		}
	}

	static function rewriteExpr(expr:Expr):Expr {
		if (expr == null) {
			return null;
		}
		inline function mk(next:ExprDef):Expr {
			return {expr: next, pos: expr.pos};
		}
		function mapArray<T>(arr:Array<T>, mapFn:(T) -> T):Array<T> {
			if (arr == null) {
				return null;
			}
			var changed = false;
			var out:Array<T> = null;
			for (i in 0...arr.length) {
				var v = arr[i];
				var nv = mapFn(v);
				if (!changed && nv != v) {
					changed = true;
					out = arr.copy();
				}
				if (changed) {
					out[i] = nv;
				}
			}
			return changed ? out : arr;
		}
		return switch (expr.expr) {
			case EMeta(meta, inner) if (meta != null && meta.name == ":markup"):
				var rewrittenInner = rewriteExpr(inner);
				switch (rewrittenInner.expr) {
					case EConst(CString(payload, _)):
						var nodeExpr = RailsMarkupParser.parseRoot(payload, rewrittenInner.pos);
						rewriteExpr(nodeExpr);
					default:
						UserCode.fail("Rails HHX inline markup expected a constant parser payload.", rewrittenInner.pos);
				}
			case EMeta(meta, inner):
				var nextInner = rewriteExpr(inner);
				if (nextInner == inner) expr else mk(EMeta(meta, nextInner));
			case EBlock(exprs):
				var next = mapArray(exprs, rewriteExpr);
				if (next == exprs) expr else mk(EBlock(next));
			case EReturn(value):
				var nextValue = value == null ? null : rewriteExpr(value);
				if (nextValue == value) expr else mk(EReturn(nextValue));
			case ECall(fn, args):
				var nextFn = rewriteExpr(fn);
				var nextArgs = mapArray(args, rewriteExpr);
				if (nextFn == fn && nextArgs == args) expr else mk(ECall(nextFn, nextArgs));
			case EArrayDecl(values):
				var nextValues = mapArray(values, rewriteExpr);
				if (nextValues == values) expr else mk(EArrayDecl(nextValues));
			case EObjectDecl(fields):
				var nextFields = mapArray(fields, function(f) {
					// Changes the field in place: a new object would lose `name_pos`,
					// which the compiler reads but `ObjectField` does not declare.
					f.expr = rewriteExpr(f.expr);
					return f;
				});
				if (nextFields == fields) expr else mk(EObjectDecl(nextFields));
			case EParenthesis(inner):
				var nextInner2 = rewriteExpr(inner);
				if (nextInner2 == inner) expr else mk(EParenthesis(nextInner2));
			case EBinop(op, left, right):
				var nextLeft = rewriteExpr(left);
				var nextRight = rewriteExpr(right);
				if (nextLeft == left && nextRight == right) expr else mk(EBinop(op, nextLeft, nextRight));
			case EUnop(op, postFix, inner):
				var nextInner3 = rewriteExpr(inner);
				if (nextInner3 == inner) expr else mk(EUnop(op, postFix, nextInner3));
			case EIf(cond, thenExpr, elseExpr):
				var nextCond = rewriteExpr(cond);
				var nextThen = rewriteExpr(thenExpr);
				var nextElse = elseExpr == null ? null : rewriteExpr(elseExpr);
				if (nextCond == cond && nextThen == thenExpr && nextElse == elseExpr) expr else mk(EIf(nextCond, nextThen, nextElse));
			case EFor(it, body):
				var nextIt = rewriteExpr(it);
				var nextBody = rewriteExpr(body);
				if (nextIt == it && nextBody == body) expr else mk(EFor(nextIt, nextBody));
			case EWhile(cond, body, normalWhile):
				var nextCond2 = rewriteExpr(cond);
				var nextBody2 = rewriteExpr(body);
				if (nextCond2 == cond && nextBody2 == body) expr else mk(EWhile(nextCond2, nextBody2, normalWhile));
			case ESwitch(subject, cases, defaultExpr):
				var nextSubject = rewriteExpr(subject);
				var nextCases = mapArray(cases, function(c) {
					// In place, for the undeclared `pos` (see EObjectDecl).
					c.values = mapArray(c.values, rewriteExpr);
					c.guard = rewriteExpr(c.guard);
					c.expr = rewriteExpr(c.expr);
					return c;
				});
				var nextDefault = defaultExpr == null ? null : rewriteExpr(defaultExpr);
				if (nextSubject == subject && nextCases == cases && nextDefault == defaultExpr) expr else mk(ESwitch(nextSubject, nextCases, nextDefault));
			case ETry(body, catches):
				var nextBody3 = rewriteExpr(body);
				var nextCatches = mapArray(catches, function(c) {
					// In place, for the undeclared `name_pos` (see EObjectDecl).
					c.expr = rewriteExpr(c.expr);
					return c;
				});
				if (nextBody3 == body && nextCatches == catches) expr else mk(ETry(nextBody3, nextCatches));
			case EFunction(kind, fn):
				if (fn == null || fn.expr == null) {
					expr;
				} else {
					var nextBody4 = rewriteExpr(fn.expr);
					if (nextBody4 == fn.expr) {
						expr;
					} else {
						var nextFn:Function = {
							args: fn.args,
							ret: fn.ret,
							expr: nextBody4,
							params: fn.params
						};
						mk(EFunction(kind, nextFn));
					}
				}
			case EVars(vars):
				var nextVars = mapArray(vars, function(v) {
					var nextExpr = v.expr == null ? null : rewriteExpr(v.expr);
					return nextExpr == v.expr ? v : {
						name: v.name,
						namePos: v.namePos,
						type: v.type,
						expr: nextExpr,
						isFinal: v.isFinal,
						meta: v.meta
					};
				});
				if (nextVars == vars) expr else mk(EVars(nextVars));
			default:
				expr;
		}
	}
}

private enum RailsAttrKind {
	Static(value:String);
	Bool;
	ExprValue(value:Expr);
}

private typedef RailsParsedAttr = {
	/** The name as text. Empty while an editor request has its cursor in a typed name. **/
	var name:String;

	/** The expression of a typed name, `<div ${TodoHooks.flashAttr}>`, for editor requests. **/
	var typedName:Null<Expr>;

	var namePos:Position;
	var kind:RailsAttrKind;
	var pos:Position;
}

/** Ends the parse of a template: an editor asks for the attributes of the tag at the cursor, and `answer` has them. **/
private class RailsAttributeRequest {
	public final answer:Expr;

	public function new(answer:Expr) {
		this.answer = answer;
	}
}

/** The text between the braces of `${...}`. `end` is the offset after the closing brace. **/
private typedef RailsCurlyContent = {
	var text:String;
	var start:Int;
	var end:Int;

	/** The cursor of an editor request is in this text and not in a string literal. **/
	var cursorInCode:Bool;
}

/**
	`FunctionArg` with the position of its name. The compiler encodes and decodes
	`name_pos`, but `haxe.macro.Expr` does not declare it.
**/
private typedef RailsPlacedArg = FunctionArg & {
	var name_pos:Position;
}

/**
	Parses one markup literal into the typed `HtmlNode` AST.

	Positions: an editor request marks the first expression, children before
	parents and in argument order, whose range contains the cursor. A generated
	expression must therefore never cover an embedded `${...}` expression, unless
	it is a parent of it. If it does, the request asks about generated code, for
	example about the identifier `rails` of `rails.action_view.HtmlNode`.
	So embedded expressions and names keep their exact source range, a generated
	call covers its whole tag, and `placeCallee` and `mkArray` move the generated
	parts of the call out of the way.
**/
private class RailsMarkupParser {
	public static function parseRoot(template:String, templatePos:Position):Expr {
		var parser = new RailsMarkupParser(template, templatePos);
		var nodes = try parser.parseNodesUntil(null) catch (request:RailsAttributeRequest) return request.answer;
		if (!parser.eof()) {
			parser.failHere("Unexpected trailing input in Rails HHX template");
		}
		return nodes.length == 1 ? nodes[0] : parser.mkFragment(nodes, templatePos);
	}

	final src:String;
	final base:{file:String, min:Int, max:Int};

	/** The position of generated code that no source text stands for. No cursor in a function body can be at offset 0. **/
	final nowhere:Position;

	/** The argument for an optional attribute that the tag does not have. **/
	final absent:Expr;

	/** The offset of the cursor from the start of `src`, or -1 when this compile is not an editor request for this file. **/
	final cursor:Int;

	var i:Int = 0;

	/** The attributes that a tag reads, while `lowerTag` runs only to find them. Null otherwise. **/
	var attributesRead:Null<Array<String>> = null;

	/** True when the tag of `attributesRead` accepts no other attribute. **/
	var refusesOthers:Bool = false;

	/** True inside `<script>` and `<style>`; see `startsMarkup`. **/
	var inCode:Bool = false;

	function new(src:String, basePos:Position) {
		this.src = src == null ? "" : src;
		base = Context.getPosInfos(basePos);
		nowhere = Context.makePosition({file: base.file, min: 0, max: 0});
		absent = {expr: EConst(CIdent("null")), pos: nowhere};
		var display = Compiler.getDisplayPos();
		cursor = display != null && isSameFile(display.file, base.file) ? display.pos - base.min : -1;
	}

	/** The compiler gives the file of the cursor as a full path, and the file of a position as its class path has it. **/
	static function isSameFile(left:String, right:String):Bool {
		return left == right
			|| (sys.FileSystem.exists(left)
				&& sys.FileSystem.exists(right)
				&& sys.FileSystem.fullPath(left) == sys.FileSystem.fullPath(right));
	}

	inline function eof():Bool {
		return i >= src.length;
	}

	inline function ch(at:Int):String {
		return src.charAt(at);
	}

	inline function startsWith(s:String):Bool {
		return s != null && i + s.length <= src.length && src.substr(i, s.length) == s;
	}

	/**
		True when a tag, a closing tag, a fragment, or a comment starts here.

		In `<script>` and `<style>`, a `<` before another character is text, as in
		a browser: `if (a < b)` and `"<% x %>"`. A `<` before a name stays a tag,
		so a helper tag in a script is still an error and never becomes text.
	**/
	function startsMarkup():Bool {
		return startsWith("<") && (!inCode || startsWith("<!--") || ~/[A-Za-z\/>]/.match(ch(i + 1)));
	}

	function skipWs():Void {
		while (!eof()) {
			var c = ch(i);
			if (c == " " || c == "\t" || c == "\n" || c == "\r") {
				i++;
			} else {
				break;
			}
		}
	}

	function makeSubPos(startOffset:Int, endOffset:Int):Position {
		var min = base.min + (startOffset < 0 ? 0 : startOffset);
		var max = base.min + (endOffset < startOffset ? startOffset : endOffset);
		if (max > base.max) {
			max = base.max;
		}
		if (min > base.max) {
			min = base.max;
		}
		return Context.makePosition({file: base.file, min: min, max: max});
	}

	/** The empty range at the start of `pos`, for generated code that must not cover the source text in `pos`. **/
	function startOf(pos:Position):Position {
		var info = Context.getPosInfos(pos);
		return Context.makePosition({file: info.file, min: info.min, max: info.min});
	}

	/** The range from the start of `first` to the end of `last`. **/
	function span(first:Position, last:Position):Position {
		var start = Context.getPosInfos(first);
		return Context.makePosition({file: start.file, min: start.min, max: Context.getPosInfos(last).max});
	}

	/**
		Moves the generated path of a node, such as
		`rails.action_view.HtmlNode.LinkTo`, from the whole tag to `at`. With the
		tag name as `at`, an editor shows the constructor for the tag name.
	**/
	function placeCallee(node:Expr, at:Position):Expr {
		return switch (node.expr) {
			case ECall(callee, args): {expr: ECall(placePath(callee, at), args), pos: node.pos};
			case EField(_, _): placePath(node, at);
			case _: node;
		}
	}

	function placePath(path:Expr, at:Position):Expr {
		return switch (path.expr) {
			case EField(target, name): {expr: EField(placePath(target, nowhere), name), pos: at};
			case other: {expr: other, pos: at};
		}
	}

	public function failHere(msg:String):Void {
		UserCode.fail(msg, makeSubPos(i, i + 1));
	}

	function expect(s:String, msg:String):Void {
		if (!startsWith(s)) {
			failHere(msg);
		}
		i += s.length;
	}

	static function isNameCharacter(c:String):Bool {
		return (c >= "a" && c <= "z")
			|| (c >= "A" && c <= "Z")
			|| (c >= "0" && c <= "9")
			|| c == "_"
			|| c == "-"
			|| c == ":"
			|| c == ".";
	}

	function readName():String {
		skipWs();
		var start = i;
		while (!eof()) {
			if (!isNameCharacter(ch(i))) {
				break;
			}
			i++;
		}
		if (i == start) {
			failHere("Expected tag or attribute name");
		}
		return src.substr(start, i - start);
	}

	function readCurlyContent():RailsCurlyContent {
		var start = i;
		var depth = 1;
		var inSingle = false;
		var inDouble = false;
		var escaped = false;
		var cursorInCode = false;
		while (!eof()) {
			var c = ch(i);
			if (i == cursor && !inSingle && !inDouble) {
				cursorInCode = true;
			}
			if (inSingle || inDouble) {
				if (!escaped && c == "\\") {
					escaped = true;
					i++;
					continue;
				}
				if (!escaped && inSingle && c == "'") {
					inSingle = false;
				} else if (!escaped && inDouble && c == "\"") {
					inDouble = false;
				}
				escaped = false;
				i++;
				continue;
			}
			if (c == "'") {
				inSingle = true;
				i++;
				continue;
			}
			if (c == "\"") {
				inDouble = true;
				i++;
				continue;
			}
			if (c == "{") {
				depth++;
				i++;
				continue;
			}
			if (c == "}") {
				depth--;
				if (depth == 0) {
					var end = i;
					i++;
					return {
						text: src.substr(start, end - start),
						start: start,
						end: end + 1,
						cursorInCode: cursorInCode
					};
				}
				i++;
				continue;
			}
			i++;
		}
		if (cursorInCode && Context.getDisplayMode().match(Default)) {
			// The user is writing `${user.` and the `}` is not there yet. The code
			// ends at the cursor, so the markup after it stays markup.
			i = cursor;
			return {
				text: src.substring(start, cursor),
				start: start,
				end: cursor + 1,
				cursorInCode: true
			};
		}
		failHere("Missing closing '}'");
		return {
			text: "",
			start: start,
			end: start,
			cursorInCode: false
		};
	}

	function parseExprInBraces():Expr {
		skipWs();
		var exprStart = i;
		if (startsWith("${")) {
			i += 2;
		} else if (startsWith("{")) {
			i += 1;
		} else {
			failHere("Expected ${...} expression");
		}
		var balanced = readCurlyContent();
		var text = StringTools.ltrim(balanced.text);
		var start = balanced.start + balanced.text.length - text.length;
		text = StringTools.rtrim(text);
		if (text.length == 0) {
			if (balanced.cursorInCode) {
				// The editor marks this expression and completes in its place.
				return {expr: EConst(CIdent("null")), pos: makeSubPos(balanced.start, balanced.end - 1)};
			}
			UserCode.fail("Expected expression", makeSubPos(exprStart, balanced.end));
		}
		if (completesFieldAt(balanced)) {
			text = src.substring(start, cursor);
		}
		return Context.parseInlineString(text, makeSubPos(start, balanced.end));
	}

	/**
		True for a completion request directly after a field access dot in code.

		Haxe then ends the expression at the cursor, also when a field name
		follows: `locals.|title`. Ordinary code tolerates the tokens that are left
		over, but the parser for expression strings rejects them ("Unexpected
		title"), so the caller must drop them.
	**/
	function completesFieldAt(content:RailsCurlyContent):Bool {
		return content.cursorInCode && ch(cursor - 1) == "." && ch(cursor - 2) != "." && Context.getDisplayMode().match(Default);
	}

	function parseForHead():{binder:String, binderPos:Position, items:Expr} {
		var head = parseExprInBraces();
		return switch (head.expr) {
			case EBinop(OpIn, left, right):
				switch (left.expr) {
					case EConst(CIdent(name)):
						{binder: name, binderPos: left.pos, items: right};
					default:
						UserCode.fail("Rails HHX <for>: binder must be an identifier, for example <for ${todo in todos}>", left.pos);
				}
			default:
				UserCode.fail("Rails HHX <for>: expected `binder in iterable`, for example <for ${todo in todos}>", head.pos);
		}
	}

	/** An array literal for the attributes or the children of the tag at `pos`. **/
	function mkArray(exprs:Array<Expr>, pos:Position):Expr {
		return {expr: EArrayDecl(exprs), pos: startOf(pos)};
	}

	function mkString(value:String, pos:Position):Expr {
		return {expr: EConst(CString(value, DoubleQuotes)), pos: pos};
	}

	function mkText(value:String, pos:Position):Expr {
		return placeCallee(macro @:pos(pos) rails.action_view.HtmlNode.Text(${mkString(value, pos)}), startOf(pos));
	}

	function mkExprText(value:Expr, pos:Position):Expr {
		return placeCallee(macro @:pos(pos) rails.action_view.HtmlNode.ExprText($value), startOf(pos));
	}

	public function mkFragment(children:Array<Expr>, pos:Position):Expr {
		return placeCallee(macro @:pos(pos) rails.action_view.HtmlNode.Fragment(${mkArray(children, pos)}), startOf(pos));
	}

	/** One node for `children`: the only child itself, or a fragment that covers exactly the source of the children. **/
	function mkBranch(children:Array<Expr>, startOffset:Int, endOffset:Int):Expr {
		return children.length == 1 ? children[0] : mkFragment(children, makeSubPos(startOffset, endOffset));
	}

	function mkElement(name:String, namePos:Position, attrs:Array<Expr>, children:Array<Expr>, pos:Position):Expr {
		return macro @:pos(pos) rails.action_view.HtmlNode.Element(${mkString(name, namePos)}, ${mkArray(attrs, pos)}, ${mkArray(children, pos)});
	}

	function mkFor(items:Expr, binderName:String, binderPos:Position, body:Expr, pos:Position):Expr {
		var arg:RailsPlacedArg = {
			name: binderName,
			name_pos: binderPos,
			type: null,
			opt: false,
			value: null,
			meta: null
		};
		var fn:Function = {
			args: [arg],
			ret: null,
			expr: {expr: EReturn(body), pos: body.pos},
			params: []
		};
		return macro @:pos(pos) rails.action_view.HtmlNode.For($items, ${
			{expr: EFunction(FArrow, fn), pos: span(binderPos, pos)}
		});
	}

	function mkIf(cond:Expr, thenNode:Expr, elseNode:Null<Expr>, pos:Position):Expr {
		return macro @:pos(pos) rails.action_view.HtmlNode.If($cond, $thenNode, ${elseNode == null ? absent : elseNode});
	}

	function mkAttr(attr:RailsParsedAttr):Expr {
		var pos = attr.pos;
		// An editor request reads the expression that the author wrote.
		var name = attr.typedName == null || Compiler.getDisplayPos() == null ? mkString(attr.name, attr.namePos) : attr.typedName;
		var node = switch (attr.kind) {
			case Static(value):
				macro @:pos(pos) rails.action_view.HtmlAttr.Static($name, $v{value});
			case Bool:
				macro @:pos(pos) rails.action_view.HtmlAttr.Bool($name);
			case ExprValue(value):
				macro @:pos(pos) rails.action_view.HtmlAttr.Expr($name, $value);
		}
		return placeCallee(node, startOf(pos));
	}

	function parseTextNodesUntilTag():Array<Expr> {
		var out:Array<Expr> = [];
		var textStart = i;
		while (!eof()) {
			if (startsMarkup() || startsWith("${")) {
				break;
			}
			i++;
		}
		if (i > textStart) {
			out.push(mkText(src.substr(textStart, i - textStart), makeSubPos(textStart, i)));
		}
		while (startsWith("${")) {
			var exprStart = i;
			var expr = parseExprInBraces();
			out.push(mkExprText(expr, makeSubPos(exprStart, i)));
			var segStart = i;
			while (!eof()) {
				if (startsMarkup() || startsWith("${")) {
					break;
				}
				i++;
			}
			if (i > segStart) {
				out.push(mkText(src.substr(segStart, i - segStart), makeSubPos(segStart, i)));
			}
		}
		return out;
	}

	function parseNodesUntil(closing:Null<String>):Array<Expr> {
		var nodes:Array<Expr> = [];
		while (!eof()) {
			if (startsWith("<!--")) {
				var commentStart = i;
				var end = src.indexOf("-->", i + 4);
				if (end == -1) {
					UserCode.fail("Unclosed HTML comment", makeSubPos(commentStart, src.length));
				}
				i = end + 3;
				continue;
			}
			if (startsWith("</")) {
				if (closing == null) {
					failHere("Unexpected closing tag");
				}
				var closeStart = i;
				i += 2;
				var name = readName();
				skipWs();
				expect(">", "Expected '>' after closing tag");
				if (name != closing) {
					UserCode.fail('Mismatched closing tag: expected </' + closing + '> but found </' + name + '>', makeSubPos(closeStart, i));
				}
				return nodes;
			}
			if (startsMarkup()) {
				nodes.push(parseTagNode());
				continue;
			}
			var textNodes = parseTextNodesUntilTag();
			for (node in textNodes) {
				nodes.push(node);
			}
		}
		if (closing != null) {
			UserCode.fail("Unclosed <" + closing + "> tag", makeSubPos(i, i));
		}
		return nodes;
	}

	function parseNodesUntilStop(shouldStop:() -> Bool):Array<Expr> {
		var nodes:Array<Expr> = [];
		while (!eof() && !shouldStop()) {
			if (startsWith("<!--")) {
				var commentStart = i;
				var end = src.indexOf("-->", i + 4);
				if (end == -1) {
					UserCode.fail("Unclosed HTML comment", makeSubPos(commentStart, src.length));
				}
				i = end + 3;
				continue;
			}
			if (startsWith("</")) {
				break;
			}
			if (startsMarkup()) {
				nodes.push(parseTagNode());
				continue;
			}
			var textNodes = parseTextNodesUntilTag();
			for (node in textNodes) {
				nodes.push(node);
			}
		}
		return nodes;
	}

	function parseNodesUntilFragmentClose(start:Int):Array<Expr> {
		var nodes:Array<Expr> = [];
		while (!eof()) {
			if (startsWith("</>")) {
				i += 3;
				return nodes;
			}
			if (startsWith("<!--")) {
				var commentStart = i;
				var end = src.indexOf("-->", i + 4);
				if (end == -1) {
					UserCode.fail("Unclosed HTML comment", makeSubPos(commentStart, src.length));
				}
				i = end + 3;
				continue;
			}
			if (startsWith("</")) {
				failHere("Unexpected closing tag");
			}
			if (startsMarkup()) {
				nodes.push(parseTagNode());
				continue;
			}
			var textNodes = parseTextNodesUntilTag();
			for (node in textNodes) {
				nodes.push(node);
			}
		}
		UserCode.fail("Unclosed <> fragment", makeSubPos(start, i));
		return nodes;
	}

	function parseTagNode():Expr {
		var tagStart = i;
		expect("<", "Expected '<' to start a tag");
		if (startsWith(">")) {
			i++;
			return mkFragment(parseNodesUntilFragmentClose(tagStart), makeSubPos(tagStart, i));
		}
		var name = readName();
		var namePos = makeSubPos(i - name.length, i);
		if (name == "if") {
			skipWs();
			var cond = parseExprInBraces();
			skipWs();
			expect(">", "Expected '>' after <if ${...}>");
			var thenStart = i;
			var thenNodes = parseNodesUntilStop(() -> startsWith("<else>") || startsWith("</if>"));
			var thenNode = mkBranch(thenNodes, thenStart, i);
			var elseNode:Null<Expr> = null;
			if (startsWith("<else>")) {
				i += "<else>".length;
				var elseStart = i;
				var elseNodes = parseNodesUntilStop(() -> startsWith("</if>"));
				elseNode = mkBranch(elseNodes, elseStart, i);
			}
			expect("</if>", "Expected </if> to close <if>");
			return placeCallee(mkIf(cond, thenNode, elseNode, makeSubPos(tagStart, i)), namePos);
		}
		if (name == "for") {
			skipWs();
			var head = parseForHead();
			skipWs();
			expect(">", "Expected '>' after <for ${...}>");
			var bodyStart = i;
			var body = mkBranch(parseNodesUntil("for"), bodyStart, i);
			return placeCallee(mkFor(head.items, head.binder, head.binderPos, body, makeSubPos(tagStart, i)), namePos);
		}
		var attrs:Array<RailsParsedAttr> = [];
		var selfClosing = false;
		while (!eof()) {
			var gap = i;
			skipWs();
			if (completesAttributeAfter(gap)) {
				throw new RailsAttributeRequest(attributesAtCursor(name, attrs));
			}
			if (startsWith("/>")) {
				selfClosing = true;
				i += 2;
				break;
			}
			if (startsWith(">")) {
				i++;
				break;
			}
			attrs.push(parseAttr());
		}
		rejectRepeatedTypedNames(attrs);
		var children:Array<Expr> = [];
		if (!selfClosing) {
			var outer = inCode;
			inCode = outer || RailsTemplateLiteralText.isCodeElement(name);
			children = parseNodesUntil(name);
			inCode = outer;
		}
		return placeCallee(lowerTag(name, namePos, attrs, children, makeSubPos(tagStart, i)), namePos);
	}

	/**
		True for a completion request at an attribute name: in the white space that
		starts at `gap`, or in the name after it.
	**/
	function completesAttributeAfter(gap:Int):Bool {
		if (cursor <= gap || i == gap || !Context.getDisplayMode().match(Default)) {
			return false;
		}
		var end = i;
		while (end < src.length && isNameCharacter(ch(end))) {
			end++;
		}
		return cursor <= end;
	}

	/**
		An object with the attributes that `tag` can still have as its fields, with
		the cursor behind its dot. Haxe answers a completion request with these
		names. The rest of the template is not read: it is often unfinished.

		`lowerTag` runs for its questions only. So the names are those that the tag
		reads, and there is no second list to keep.
	**/
	function attributesAtCursor(tag:String, attrs:Array<RailsParsedAttr>):Expr {
		var written = attrs.copy();
		try {
			if (cursor > i) {
				// The name that the user is writing.
				parseAttr();
			}
			while (!eof()) {
				skipWs();
				if (startsWith("/") || startsWith(">")) {
					break;
				}
				written.push(parseAttr());
			}
		} catch (_:haxe.macro.Expr.Error) {}

		attributesRead = [];
		refusesOthers = false;
		// A tag without its text or its children stops here, after its questions.
		try {
			lowerTag(tag, nowhere, written, [], nowhere);
		} catch (_:haxe.macro.Expr.Error) {}
		var names = refusesOthers ? attributesRead : attributesRead.concat(RailsMarkupAttributes.of(tag));

		var fields:Array<UnfinishedName> = [];
		for (name in names) {
			if (!Lambda.exists(written, attr -> attr.name == name) && !Lambda.exists(fields, field -> field.name == name)) {
				fields.push({name: name, type: macro :rails.action_view.HtmlAttr, pos: nowhere});
			}
		}
		var at = makeSubPos(cursor, cursor);
		var owner = EditorRequest.unfinishedNames(fields);
		return {expr: EDisplay(macro @:pos(at) (null : $owner), DKDot), pos: at};
	}

	function parseAttr():RailsParsedAttr {
		var attrStart = i;
		var typedName = startsWith("${") ? parseExprInBraces() : null;
		var name = typedName == null ? readName() : resolveTypedName(typedName, attrStart);
		var namePos = typedName == null ? makeSubPos(i - name.length, i) : typedName.pos;
		skipWs();
		if (!startsWith("=")) {
			var pos = makeSubPos(attrStart, i);
			return {
				name: name,
				typedName: typedName,
				namePos: namePos,
				kind: Bool,
				pos: pos
			};
		}
		i++;
		skipWs();
		if (startsWith("\"") || startsWith("'")) {
			var quote = ch(i);
			i++;
			var valueStart = i;
			while (!eof() && ch(i) != quote) {
				i++;
			}
			if (eof()) {
				UserCode.fail("Unclosed attribute string", makeSubPos(valueStart, i));
			}
			var value = src.substr(valueStart, i - valueStart);
			i++;
			var pos2 = makeSubPos(attrStart, i);
			return {
				name: name,
				typedName: typedName,
				namePos: namePos,
				kind: Static(value),
				pos: pos2
			};
		}
		if (startsWith("${") || startsWith("{")) {
			var expr = parseExprInBraces();
			var pos3 = makeSubPos(attrStart, i);
			return {
				name: name,
				typedName: typedName,
				namePos: namePos,
				kind: ExprValue(expr),
				pos: pos3
			};
		}
		failHere("Expected quoted string or ${...} attribute value");
		return null;
	}

	/** The name behind `${...}`, or no name yet when the cursor of an editor request is in it. **/
	function resolveTypedName(expr:Expr, start:Int):String {
		return cursor >= start && cursor <= i ? "" : RailsAttributeName.resolve(expr);
	}

	/**
		Stops when a typed name repeats an attribute of the tag. The browser drops
		the second one, and the source does not show that the two are the same.
	**/
	function rejectRepeatedTypedNames(attrs:Array<RailsParsedAttr>):Void {
		var seen = new Map<String, RailsParsedAttr>();
		for (attr in attrs) {
			var name = attr.name.toLowerCase();
			var first = seen.get(name);
			if (first == null) {
				seen.set(name, attr);
			} else if (name != "" && (first.typedName != null || attr.typedName != null)) {
				UserCode.fail('Rails HHX attribute "${attr.name}" is on this tag twice. Remove one of them.', attr.pos);
			}
		}
	}

	function lowerTag(name:String, namePos:Position, attrs:Array<RailsParsedAttr>, children:Array<Expr>, pos:Position):Expr {
		return switch (name) {
			case "doctype_html":
				rejectChildren(name, children, pos);
				rejectAttrs(name, attrs, pos);
				macro @:pos(pos) rails.action_view.HtmlNode.DoctypeHtml;
			case "form_with":
				var url = requireAttrValue(attrs, "url", pos);
				var helperAttrs = attrsExcept(attrs, ["url", "scope", "model"]);
				var model = attrValue(attrs, "model");
				if (model != null) {
					// `model=${record}` binds the form to a record. The typed
					// constructor requires the `ModelKey` of that record's model.
					macro @:pos(pos) rails.action_view.HtmlNode.FormWithModel($model, $url, ${recordScope(model, attrValue(attrs, "scope"), pos)},
						${mkArray(helperAttrs.map(mkAttr), pos)}, ${mkArray(children, pos)});
				} else {
					var scope = requireAttrValue(attrs, "scope", pos);
					macro @:pos(pos) rails.action_view.HtmlNode.FormWith($url, $scope, ${mkArray(helperAttrs.map(mkAttr), pos)}, ${mkArray(children, pos)});
				}
			case "fields_for":
				var association = requireAttrValue(attrs, "name", pos);
				rejectUnknownAttrs(name, attrs, ["name", "record"], pos);
				macro @:pos(pos) rails.action_view.HtmlNode.FormFieldsFor($association, ${attrValue(attrs, "record") ?? absent}, ${mkArray(children, pos)});
			case "hidden_field":
				var fieldName = requireAttrValue(attrs, "name", pos);
				var value = requireAttrValue(attrs, "value", pos);
				warnIgnored(name, [], children);
				var hiddenAttrs = attrsExcept(attrs, ["name", "value"]);
				macro @:pos(pos) rails.action_view.HtmlNode.FormHiddenField($fieldName, $value, ${mkArray(hiddenAttrs.map(mkAttr), pos)});
			case "field_label":
				var labelName = requireAttrValue(attrs, "name", pos);
				var text = attrValueOrTextChildren(attrs, children, "field_label", pos);
				var labelAttrs = attrsExcept(attrs, ["name", "text"]);
				macro @:pos(pos) rails.action_view.HtmlNode.FormLabel($labelName, $text, ${mkArray(labelAttrs.map(mkAttr), pos)});
			case input if (RailsFormInputs.nodeOf(input) != null):
				var node = RailsFormInputs.nodeOf(input);
				var fieldName = requireAttrValue(attrs, "name", pos);
				warnIgnored(name, [], children);
				var fieldAttrs = attrsExcept(attrs, ["name"]);
				macro @:pos(pos) rails.action_view.HtmlNode.$node($fieldName, ${mkArray(fieldAttrs.map(mkAttr), pos)});
			case "select":
				rejectChildren(name, children, pos);
				var selectName = requireAttrValue(attrs, "name", pos);
				var selectOptions = requireAttrValue(attrs, "options", pos);
				if (isTextList(selectOptions)
					|| isPairList(selectOptions)
					&& Lambda.exists(CHOICE_PARTS, part -> attrValue(attrs, part) != null)) {
					var selectAttrs = attrsExcept(attrs, ["name", "options"]);
					macro @:pos(pos) rails.action_view.HtmlNode.FormSelect($selectName, $selectOptions, ${mkArray(selectAttrs.map(mkAttr), pos)});
				} else {
					formChoices(name, macro Select, attrs, pos);
				}
			case "collection_radio_buttons":
				rejectChildren(name, children, pos);
				formChoices(name, macro RadioButtons, attrs, pos);
			case "collection_check_boxes":
				rejectChildren(name, children, pos);
				formChoices(name, macro CheckBoxes, attrs, pos);
			case "field_errors":
				rejectChildren(name, children, pos);
				var errorFieldName = requireAttrValue(attrs, "name", pos);
				var errorAttrs = attrsExcept(attrs, ["name"]);
				macro @:pos(pos) rails.action_view.HtmlNode.FormFieldErrors($errorFieldName, ${mkArray(errorAttrs.map(mkAttr), pos)});
			case "submit":
				var submitText = attrValueOrTextChildren(attrs, children, "submit", pos);
				var submitAttrs = attrsExcept(attrs, ["text"]);
				macro @:pos(pos) rails.action_view.HtmlNode.FormSubmit($submitText, ${mkArray(submitAttrs.map(mkAttr), pos)});
			case "link_to":
				var url = requireAttrValue(attrs, "url", pos);
				var linkAttrs = attrsExcept(attrs, ["text", "url"]);
				var explicitText = attrValue(attrs, "text");
				if (explicitText != null) {
					macro @:pos(pos) rails.action_view.HtmlNode.LinkTo($explicitText, $url, ${mkArray(linkAttrs.map(mkAttr), pos)});
				} else {
					var label = textChildExpr(children, pos);
					if (label != null) {
						macro @:pos(pos) rails.action_view.HtmlNode.LinkTo($label, $url, ${mkArray(linkAttrs.map(mkAttr), pos)});
					} else if (children.length > 0) {
						macro @:pos(pos) rails.action_view.HtmlNode.LinkToBlock($url, ${mkArray(linkAttrs.map(mkAttr), pos)}, ${mkArray(children, pos)});
					} else {
						UserCode.fail('Rails HHX <link_to> expects text/expression children, text="...", or nested markup children.', pos);
						macro null;
					}
				}
			case "image_tag":
				rejectChildren(name, children, pos);
				var src = attrValue(attrs, "src");
				var source = attrValue(attrs, "source");
				if (src != null && source != null) {
					UserCode.fail('Rails HHX <image_tag> accepts src=... or source=..., not both.', pos);
				}
				if (src == null && source == null) {
					UserCode.fail('Rails HHX <image_tag> expects src=... or source=....', pos);
				}
				var imageSource = src == null ? source : src;
				var imageAttrs = attrsExcept(attrs, ["src", "source"]);
				macro @:pos(pos) rails.action_view.HtmlNode.ImageTag($imageSource, ${mkArray(imageAttrs.map(mkAttr), pos)});
			case "picture_tag":
				rejectChildren(name, children, pos);
				var src = attrValue(attrs, "src");
				var source = attrValue(attrs, "source");
				if (src != null && source != null) {
					UserCode.fail('Rails HHX <picture_tag> accepts src=... or source=..., not both.', pos);
				}
				if (src == null && source == null) {
					UserCode.fail('Rails HHX <picture_tag> expects src=... or source=....', pos);
				}
				var pictureSource = src == null ? source : src;
				var pictureAttrs = attrsExcept(attrs, ["src", "source"]);
				macro @:pos(pos) rails.action_view.HtmlNode.PictureTag($pictureSource, ${mkArray(pictureAttrs.map(mkAttr), pos)});
			case "favicon_link_tag":
				rejectChildren(name, children, pos);
				var src = attrValue(attrs, "src");
				var source = attrValue(attrs, "source");
				if (src != null && source != null) {
					UserCode.fail('Rails HHX <favicon_link_tag> accepts src=... or source=..., not both.', pos);
				}
				if (src == null && source == null) {
					UserCode.fail('Rails HHX <favicon_link_tag> expects src=... or source=....', pos);
				}
				var faviconSource = src == null ? source : src;
				var faviconAttrs = attrsExcept(attrs, ["src", "source"]);
				macro @:pos(pos) rails.action_view.HtmlNode.FaviconLinkTag($faviconSource, ${mkArray(faviconAttrs.map(mkAttr), pos)});
			case "preload_link_tag":
				rejectChildren(name, children, pos);
				var src = attrValue(attrs, "src");
				var source = attrValue(attrs, "source");
				if (src != null && source != null) {
					UserCode.fail('Rails HHX <preload_link_tag> accepts src=... or source=..., not both.', pos);
				}
				if (src == null && source == null) {
					UserCode.fail('Rails HHX <preload_link_tag> expects src=... or source=....', pos);
				}
				var preloadSource = src == null ? source : src;
				var preloadAttrs = attrsExcept(attrs, ["src", "source"]);
				macro @:pos(pos) rails.action_view.HtmlNode.PreloadLinkTag($preloadSource, ${mkArray(preloadAttrs.map(mkAttr), pos)});
			case "javascript_include_tag":
				rejectChildren(name, children, pos);
				var src = attrValue(attrs, "src");
				var source = attrValue(attrs, "source");
				if (src != null && source != null) {
					UserCode.fail('Rails HHX <javascript_include_tag> accepts src=... or source=..., not both.', pos);
				}
				if (src == null && source == null) {
					UserCode.fail('Rails HHX <javascript_include_tag> expects src=... or source=....', pos);
				}
				var scriptSource = src == null ? source : src;
				var scriptAttrs = attrsExcept(attrs, ["src", "source"]);
				macro @:pos(pos) rails.action_view.HtmlNode.JavascriptIncludeTag($scriptSource, ${mkArray(scriptAttrs.map(mkAttr), pos)});
			case "javascript_tag":
				rejectChildren(name, children, pos);
				var content = requireAttrValue(attrs, "content", pos);
				var scriptAttrs = attrsExcept(attrs, ["content"]);
				macro @:pos(pos) rails.action_view.HtmlNode.JavascriptTag($content, ${mkArray(scriptAttrs.map(mkAttr), pos)});
			case "auto_discovery_link_tag":
				rejectChildren(name, children, pos);
				var feedType = requireAttrValue(attrs, "type", pos);
				var url = requireAttrValue(attrs, "url", pos);
				var feedAttrs = attrsExcept(attrs, ["type", "url"]);
				macro @:pos(pos) rails.action_view.HtmlNode.AutoDiscoveryLinkTag($feedType, $url, ${mkArray(feedAttrs.map(mkAttr), pos)});
			case "audio_tag":
				rejectChildren(name, children, pos);
				var src = attrValue(attrs, "src");
				var source = attrValue(attrs, "source");
				if (src != null && source != null) {
					UserCode.fail('Rails HHX <audio_tag> accepts src=... or source=..., not both.', pos);
				}
				if (src == null && source == null) {
					UserCode.fail('Rails HHX <audio_tag> expects src=... or source=....', pos);
				}
				var audioSource = src == null ? source : src;
				var audioAttrs = attrsExcept(attrs, ["src", "source"]);
				macro @:pos(pos) rails.action_view.HtmlNode.AudioTag($audioSource, ${mkArray(audioAttrs.map(mkAttr), pos)});
			case "video_tag":
				rejectChildren(name, children, pos);
				var src = attrValue(attrs, "src");
				var source = attrValue(attrs, "source");
				if (src != null && source != null) {
					UserCode.fail('Rails HHX <video_tag> accepts src=... or source=..., not both.', pos);
				}
				if (src == null && source == null) {
					UserCode.fail('Rails HHX <video_tag> expects src=... or source=....', pos);
				}
				var videoSource = src == null ? source : src;
				var videoAttrs = attrsExcept(attrs, ["src", "source"]);
				macro @:pos(pos) rails.action_view.HtmlNode.VideoTag($videoSource, ${mkArray(videoAttrs.map(mkAttr), pos)});
			case "mail_to":
				var email = requireAttrValue(attrs, "email", pos);
				var explicitText = attrValue(attrs, "text");
				var label = explicitText == null ? textChildExpr(children, pos) : explicitText;
				if (label == null && children.length > 0) {
					UserCode.fail('Rails HHX <mail_to> accepts only text/expression children when text=... is omitted.', pos);
				}
				var mailAttrs = attrsExcept(attrs, ["email", "text"]);
				macro @:pos(pos) rails.action_view.HtmlNode.MailTo($email, ${label == null ? absent : label}, ${mkArray(mailAttrs.map(mkAttr), pos)});
			case "phone_to":
				var phone = requireAttrValue(attrs, "phone", pos);
				var explicitText = attrValue(attrs, "text");
				var label = explicitText == null ? textChildExpr(children, pos) : explicitText;
				if (label == null && children.length > 0) {
					UserCode.fail('Rails HHX <phone_to> accepts only text/expression children when text=... is omitted.', pos);
				}
				var phoneAttrs = attrsExcept(attrs, ["phone", "text"]);
				macro @:pos(pos) rails.action_view.HtmlNode.PhoneTo($phone, ${label == null ? absent : label}, ${mkArray(phoneAttrs.map(mkAttr), pos)});
			case "sms_to":
				var phone = requireAttrValue(attrs, "phone", pos);
				var explicitText = attrValue(attrs, "text");
				var label = explicitText == null ? textChildExpr(children, pos) : explicitText;
				if (label == null && children.length > 0) {
					UserCode.fail('Rails HHX <sms_to> accepts only text/expression children when text=... is omitted.', pos);
				}
				var smsAttrs = attrsExcept(attrs, ["phone", "text"]);
				macro @:pos(pos) rails.action_view.HtmlNode.SmsTo($phone, ${label == null ? absent : label}, ${mkArray(smsAttrs.map(mkAttr), pos)});
			case "pluralize":
				rejectChildren(name, children, pos);
				var count = requireAttrValue(attrs, "count", pos);
				var singular = requireAttrValue(attrs, "singular", pos);
				var plural = attrValue(attrs, "plural");
				rejectUnknownAttrs(name, attrs, ["count", "singular", "plural"], pos);
				macro @:pos(pos) rails.action_view.HtmlNode.Pluralize($count, $singular, ${plural == null ? absent : plural});
			case "simple_format":
				rejectChildren(name, children, pos);
				var text = requireAttrValue(attrs, "text", pos);
				var simpleFormatAttrs = attrsExcept(attrs, ["text"]);
				macro @:pos(pos) rails.action_view.HtmlNode.SimpleFormat($text, ${mkArray(simpleFormatAttrs.map(mkAttr), pos)});
			case "truncate":
				rejectChildren(name, children, pos);
				var text = requireAttrValue(attrs, "text", pos);
				var length = attrValue(attrs, "length");
				var omission = attrValue(attrs, "omission");
				rejectUnknownAttrs(name, attrs, ["text", "length", "omission"], pos);
				macro @:pos(pos) rails.action_view.HtmlNode.Truncate($text, ${length == null ? absent : length}, ${omission == null ? absent : omission});
			case "excerpt":
				rejectChildren(name, children, pos);
				var text = requireAttrValue(attrs, "text", pos);
				var phrase = requireAttrValue(attrs, "phrase", pos);
				var radius = attrValue(attrs, "radius");
				var omission = attrValue(attrs, "omission");
				rejectUnknownAttrs(name, attrs, ["text", "phrase", "radius", "omission"], pos);
				macro @:pos(pos) rails.action_view.HtmlNode.Excerpt($text, $phrase, ${radius == null ? absent : radius},
					${omission == null ? absent : omission});
			case "highlight":
				rejectChildren(name, children, pos);
				var text = requireAttrValue(attrs, "text", pos);
				var phrase = requireAttrValue(attrs, "phrase", pos);
				var highlighter = attrValue(attrs, "highlighter");
				var sanitize = attrValue(attrs, "sanitize");
				rejectUnknownAttrs(name, attrs, ["text", "phrase", "highlighter", "sanitize"], pos);
				macro @:pos(pos) rails.action_view.HtmlNode.Highlight($text, $phrase, ${highlighter == null ? absent : highlighter},
					${sanitize == null ? absent : sanitize});
			case "word_wrap":
				rejectChildren(name, children, pos);
				var text = requireAttrValue(attrs, "text", pos);
				var lineWidth = attrValue(attrs, "line_width");
				var breakSequence = attrValue(attrs, "break_sequence");
				rejectUnknownAttrs(name, attrs, ["text", "line_width", "break_sequence"], pos);
				macro @:pos(pos) rails.action_view.HtmlNode.WordWrap($text, ${lineWidth == null ? absent : lineWidth},
					${breakSequence == null ? absent : breakSequence});
			case "sanitize":
				rejectChildren(name, children, pos);
				var html = requireAttrValue(attrs, "html", pos);
				var tags = attrValue(attrs, "tags");
				var attributes = attrValue(attrs, "attributes");
				rejectUnknownAttrs(name, attrs, ["html", "tags", "attributes"], pos);
				macro @:pos(pos) rails.action_view.HtmlNode.Sanitize($html, ${tags == null ? absent : tags}, ${attributes == null ? absent : attributes});
			case "sanitize_css":
				rejectChildren(name, children, pos);
				var style = requireAttrValue(attrs, "style", pos);
				rejectUnknownAttrs(name, attrs, ["style"], pos);
				macro @:pos(pos) rails.action_view.HtmlNode.SanitizeCss($style);
			case "strip_tags":
				rejectChildren(name, children, pos);
				var html = requireAttrValue(attrs, "html", pos);
				rejectUnknownAttrs(name, attrs, ["html"], pos);
				macro @:pos(pos) rails.action_view.HtmlNode.StripTags($html);
			case "strip_links":
				rejectChildren(name, children, pos);
				var html = requireAttrValue(attrs, "html", pos);
				rejectUnknownAttrs(name, attrs, ["html"], pos);
				macro @:pos(pos) rails.action_view.HtmlNode.StripLinks($html);
			case "to_sentence":
				rejectChildren(name, children, pos);
				var items = requireAttrValue(attrs, "items", pos);
				var wordsConnector = attrValue(attrs, "words_connector");
				var twoWordsConnector = attrValue(attrs, "two_words_connector");
				var lastWordConnector = attrValue(attrs, "last_word_connector");
				rejectUnknownAttrs(name, attrs, ["items", "words_connector", "two_words_connector", "last_word_connector"], pos);
				macro @:pos(pos) rails.action_view.HtmlNode.ToSentence($items, ${wordsConnector == null ? absent : wordsConnector},
					${twoWordsConnector == null ? absent : twoWordsConnector}, ${lastWordConnector == null ? absent : lastWordConnector});
			case "escape_once":
				rejectChildren(name, children, pos);
				var html = requireAttrValue(attrs, "html", pos);
				rejectUnknownAttrs(name, attrs, ["html"], pos);
				macro @:pos(pos) rails.action_view.HtmlNode.EscapeOnce($html);
			case "cdata_section":
				rejectChildren(name, children, pos);
				var content = requireAttrValue(attrs, "content", pos);
				rejectUnknownAttrs(name, attrs, ["content"], pos);
				macro @:pos(pos) rails.action_view.HtmlNode.CdataSection($content);
			case "safe_join":
				rejectChildren(name, children, pos);
				var items = requireAttrValue(attrs, "items", pos);
				var separator = attrValue(attrs, "separator");
				rejectUnknownAttrs(name, attrs, ["items", "separator"], pos);
				macro @:pos(pos) rails.action_view.HtmlNode.SafeJoin($items, ${separator == null ? absent : separator});
			case "token_list":
				rejectChildren(name, children, pos);
				var tokens = requireAttrValue(attrs, "tokens", pos);
				rejectUnknownAttrs(name, attrs, ["tokens"], pos);
				macro @:pos(pos) rails.action_view.HtmlNode.TokenList($tokens);
			case "class_names":
				rejectChildren(name, children, pos);
				var tokens = requireAttrValue(attrs, "tokens", pos);
				rejectUnknownAttrs(name, attrs, ["tokens"], pos);
				macro @:pos(pos) rails.action_view.HtmlNode.ClassNames($tokens);
			case "cycle":
				rejectChildren(name, children, pos);
				var values = requireAttrValue(attrs, "values", pos);
				var cycleName = attrValue(attrs, "name");
				rejectUnknownAttrs(name, attrs, ["values", "name"], pos);
				macro @:pos(pos) rails.action_view.HtmlNode.Cycle($values, ${cycleName == null ? absent : cycleName});
			case "current_cycle":
				rejectChildren(name, children, pos);
				var cycleName = attrValue(attrs, "name");
				rejectUnknownAttrs(name, attrs, ["name"], pos);
				macro @:pos(pos) rails.action_view.HtmlNode.CurrentCycle(${cycleName == null ? absent : cycleName});
			case "reset_cycle":
				rejectChildren(name, children, pos);
				var cycleName = attrValue(attrs, "name");
				rejectUnknownAttrs(name, attrs, ["name"], pos);
				macro @:pos(pos) rails.action_view.HtmlNode.ResetCycle(${cycleName == null ? absent : cycleName});
			case "time_ago_in_words":
				rejectChildren(name, children, pos);
				var from = requireAttrValue(attrs, "from", pos);
				var includeSeconds = attrValue(attrs, "include_seconds");
				rejectUnknownAttrs(name, attrs, ["from", "include_seconds"], pos);
				macro @:pos(pos) rails.action_view.HtmlNode.TimeAgoInWords($from, ${includeSeconds == null ? absent : includeSeconds});
			case "distance_of_time_in_words":
				rejectChildren(name, children, pos);
				var from = requireAttrValue(attrs, "from", pos);
				var to = requireAttrValue(attrs, "to", pos);
				var includeSeconds = attrValue(attrs, "include_seconds");
				rejectUnknownAttrs(name, attrs, ["from", "to", "include_seconds"], pos);
				macro @:pos(pos) rails.action_view.HtmlNode.DistanceOfTimeInWords($from, $to, ${includeSeconds == null ? absent : includeSeconds});
			case "time_tag":
				rejectChildren(name, children, pos);
				var time = requireAttrValue(attrs, "time", pos);
				var label = attrValue(attrs, "text");
				var timeTagAttrs = attrsExcept(attrs, ["time", "text"]);
				macro @:pos(pos) rails.action_view.HtmlNode.TimeTag($time, ${label == null ? absent : label}, ${mkArray(timeTagAttrs.map(mkAttr), pos)});
			case "number_to_currency":
				rejectChildren(name, children, pos);
				var number = requireAttrValue(attrs, "number", pos);
				var unit = attrValue(attrs, "unit");
				var precision = attrValue(attrs, "precision");
				rejectUnknownAttrs(name, attrs, ["number", "unit", "precision"], pos);
				macro @:pos(pos) rails.action_view.HtmlNode.NumberToCurrency($number, ${unit == null ? absent : unit},
					${precision == null ? absent : precision});
			case "number_to_percentage":
				rejectChildren(name, children, pos);
				var number = requireAttrValue(attrs, "number", pos);
				var precision = attrValue(attrs, "precision");
				rejectUnknownAttrs(name, attrs, ["number", "precision"], pos);
				macro @:pos(pos) rails.action_view.HtmlNode.NumberToPercentage($number, ${precision == null ? absent : precision});
			case "number_to_human":
				rejectChildren(name, children, pos);
				var number = requireAttrValue(attrs, "number", pos);
				var precision = attrValue(attrs, "precision");
				rejectUnknownAttrs(name, attrs, ["number", "precision"], pos);
				macro @:pos(pos) rails.action_view.HtmlNode.NumberToHuman($number, ${precision == null ? absent : precision});
			case "number_to_human_size":
				rejectChildren(name, children, pos);
				var number = requireAttrValue(attrs, "number", pos);
				var precision = attrValue(attrs, "precision");
				rejectUnknownAttrs(name, attrs, ["number", "precision"], pos);
				macro @:pos(pos) rails.action_view.HtmlNode.NumberToHumanSize($number, ${precision == null ? absent : precision});
			case "number_with_precision":
				rejectChildren(name, children, pos);
				var number = requireAttrValue(attrs, "number", pos);
				var precision = attrValue(attrs, "precision");
				var significant = attrValue(attrs, "significant");
				var delimiter = attrValue(attrs, "delimiter");
				var separator = attrValue(attrs, "separator");
				var stripInsignificantZeros = attrValue(attrs, "strip_insignificant_zeros");
				rejectUnknownAttrs(name, attrs, [
					"number",
					"precision",
					"significant",
					"delimiter",
					"separator",
					"strip_insignificant_zeros"
				], pos);
				macro @:pos(pos) rails.action_view.HtmlNode.NumberWithPrecision($number, ${precision == null ? absent : precision},
					${significant == null ? absent : significant}, ${delimiter == null ? absent : delimiter}, ${separator == null ? absent : separator},
					${stripInsignificantZeros == null ? absent : stripInsignificantZeros});
			case "number_with_delimiter":
				rejectChildren(name, children, pos);
				var number = requireAttrValue(attrs, "number", pos);
				var delimiter = attrValue(attrs, "delimiter");
				var separator = attrValue(attrs, "separator");
				rejectUnknownAttrs(name, attrs, ["number", "delimiter", "separator"], pos);
				macro @:pos(pos) rails.action_view.HtmlNode.NumberWithDelimiter($number, ${delimiter == null ? absent : delimiter},
					${separator == null ? absent : separator});
			case "number_to_delimited":
				rejectChildren(name, children, pos);
				var number = requireAttrValue(attrs, "number", pos);
				var delimiter = attrValue(attrs, "delimiter");
				var separator = attrValue(attrs, "separator");
				rejectUnknownAttrs(name, attrs, ["number", "delimiter", "separator"], pos);
				macro @:pos(pos) rails.action_view.HtmlNode.NumberToDelimited($number, ${delimiter == null ? absent : delimiter},
					${separator == null ? absent : separator});
			case "number_to_phone":
				rejectChildren(name, children, pos);
				var number = requireAttrValue(attrs, "number", pos);
				var areaCode = attrValue(attrs, "area_code");
				var delimiter = attrValue(attrs, "delimiter");
				var extension = attrValue(attrs, "extension");
				var countryCode = attrValue(attrs, "country_code");
				rejectUnknownAttrs(name, attrs, ["number", "area_code", "delimiter", "extension", "country_code"], pos);
				macro @:pos(pos) rails.action_view.HtmlNode.NumberToPhone($number, ${areaCode == null ? absent : areaCode},
					${delimiter == null ? absent : delimiter}, ${extension == null ? absent : extension}, ${countryCode == null ? absent : countryCode});
			case "button_tag":
				var buttonAttrs = attrsExcept(attrs, ["text"]);
				var explicitText = attrValue(attrs, "text");
				var content = explicitText == null ? textChildExpr(children, pos) : explicitText;
				if (content == null) {
					if (children.length > 0) {
						UserCode.fail('Rails HHX <button_tag> accepts only text/expression children when text="..." is omitted.', pos);
					} else {
						UserCode.fail('Rails HHX <button_tag> expects text="..." or text/expression children.', pos);
					}
					macro null;
				} else {
					macro @:pos(pos) rails.action_view.HtmlNode.ButtonTag($content, ${mkArray(buttonAttrs.map(mkAttr), pos)});
				}
			case "submit_tag":
				var submitAttrs = attrsExcept(attrs, ["value", "text"]);
				var value = attrValue(attrs, "value");
				var text = attrValue(attrs, "text");
				if (value != null && text != null) {
					UserCode.fail('Rails HHX <submit_tag> accepts value=... or text=..., not both.', pos);
				}
				var submitValue = value != null ? value : (text != null ? text : textChildExpr(children, pos));
				if (submitValue == null) {
					if (children.length > 0) {
						UserCode.fail('Rails HHX <submit_tag> accepts only text/expression children when value=... or text=... is omitted.', pos);
					} else {
						UserCode.fail('Rails HHX <submit_tag> expects value=..., text=..., or text/expression children.', pos);
					}
					macro null;
				} else {
					macro @:pos(pos) rails.action_view.HtmlNode.SubmitTag($submitValue, ${mkArray(submitAttrs.map(mkAttr), pos)});
				}
			case "text_field_tag":
				rejectChildren(name, children, pos);
				var fieldName = requireAttrValue(attrs, "name", pos);
				var value = attrValue(attrs, "value");
				var fieldAttrs = attrsExcept(attrs, ["name", "value"]);
				macro @:pos(pos) rails.action_view.HtmlNode.TextFieldTag($fieldName, ${value == null ? absent : value},
					${mkArray(fieldAttrs.map(mkAttr), pos)});
			case "search_field_tag":
				rejectChildren(name, children, pos);
				var fieldName = requireAttrValue(attrs, "name", pos);
				var value = attrValue(attrs, "value");
				var fieldAttrs = attrsExcept(attrs, ["name", "value"]);
				macro @:pos(pos) rails.action_view.HtmlNode.SearchFieldTag($fieldName, ${value == null ? absent : value},
					${mkArray(fieldAttrs.map(mkAttr), pos)});
			case "email_field_tag":
				rejectChildren(name, children, pos);
				var fieldName = requireAttrValue(attrs, "name", pos);
				var value = attrValue(attrs, "value");
				var fieldAttrs = attrsExcept(attrs, ["name", "value"]);
				macro @:pos(pos) rails.action_view.HtmlNode.EmailFieldTag($fieldName, ${value == null ? absent : value},
					${mkArray(fieldAttrs.map(mkAttr), pos)});
			case "telephone_field_tag":
				rejectChildren(name, children, pos);
				var fieldName = requireAttrValue(attrs, "name", pos);
				var value = attrValue(attrs, "value");
				var fieldAttrs = attrsExcept(attrs, ["name", "value"]);
				macro @:pos(pos) rails.action_view.HtmlNode.TelephoneFieldTag($fieldName, ${value == null ? absent : value},
					${mkArray(fieldAttrs.map(mkAttr), pos)});
			case "url_field_tag":
				rejectChildren(name, children, pos);
				var fieldName = requireAttrValue(attrs, "name", pos);
				var value = attrValue(attrs, "value");
				var fieldAttrs = attrsExcept(attrs, ["name", "value"]);
				macro @:pos(pos) rails.action_view.HtmlNode.UrlFieldTag($fieldName, ${value == null ? absent : value}, ${mkArray(fieldAttrs.map(mkAttr), pos)});
			case "number_field_tag":
				rejectChildren(name, children, pos);
				var fieldName = requireAttrValue(attrs, "name", pos);
				var value = attrValue(attrs, "value");
				var fieldAttrs = attrsExcept(attrs, ["name", "value"]);
				macro @:pos(pos) rails.action_view.HtmlNode.NumberFieldTag($fieldName, ${value == null ? absent : value},
					${mkArray(fieldAttrs.map(mkAttr), pos)});
			case "range_field_tag":
				rejectChildren(name, children, pos);
				var fieldName = requireAttrValue(attrs, "name", pos);
				var value = attrValue(attrs, "value");
				var fieldAttrs = attrsExcept(attrs, ["name", "value"]);
				macro @:pos(pos) rails.action_view.HtmlNode.RangeFieldTag($fieldName, ${value == null ? absent : value},
					${mkArray(fieldAttrs.map(mkAttr), pos)});
			case "color_field_tag":
				rejectChildren(name, children, pos);
				var fieldName = requireAttrValue(attrs, "name", pos);
				var value = attrValue(attrs, "value");
				var fieldAttrs = attrsExcept(attrs, ["name", "value"]);
				macro @:pos(pos) rails.action_view.HtmlNode.ColorFieldTag($fieldName, ${value == null ? absent : value},
					${mkArray(fieldAttrs.map(mkAttr), pos)});
			case "date_field_tag":
				rejectChildren(name, children, pos);
				var fieldName = requireAttrValue(attrs, "name", pos);
				var value = attrValue(attrs, "value");
				var fieldAttrs = attrsExcept(attrs, ["name", "value"]);
				macro @:pos(pos) rails.action_view.HtmlNode.DateFieldTag($fieldName, ${value == null ? absent : value},
					${mkArray(fieldAttrs.map(mkAttr), pos)});
			case "time_field_tag":
				rejectChildren(name, children, pos);
				var fieldName = requireAttrValue(attrs, "name", pos);
				var value = attrValue(attrs, "value");
				var fieldAttrs = attrsExcept(attrs, ["name", "value"]);
				macro @:pos(pos) rails.action_view.HtmlNode.TimeFieldTag($fieldName, ${value == null ? absent : value},
					${mkArray(fieldAttrs.map(mkAttr), pos)});
			case "datetime_field_tag":
				rejectChildren(name, children, pos);
				var fieldName = requireAttrValue(attrs, "name", pos);
				var value = attrValue(attrs, "value");
				var fieldAttrs = attrsExcept(attrs, ["name", "value"]);
				macro @:pos(pos) rails.action_view.HtmlNode.DatetimeFieldTag($fieldName, ${value == null ? absent : value},
					${mkArray(fieldAttrs.map(mkAttr), pos)});
			case "month_field_tag":
				rejectChildren(name, children, pos);
				var fieldName = requireAttrValue(attrs, "name", pos);
				var value = attrValue(attrs, "value");
				var fieldAttrs = attrsExcept(attrs, ["name", "value"]);
				macro @:pos(pos) rails.action_view.HtmlNode.MonthFieldTag($fieldName, ${value == null ? absent : value},
					${mkArray(fieldAttrs.map(mkAttr), pos)});
			case "week_field_tag":
				rejectChildren(name, children, pos);
				var fieldName = requireAttrValue(attrs, "name", pos);
				var value = attrValue(attrs, "value");
				var fieldAttrs = attrsExcept(attrs, ["name", "value"]);
				macro @:pos(pos) rails.action_view.HtmlNode.WeekFieldTag($fieldName, ${value == null ? absent : value},
					${mkArray(fieldAttrs.map(mkAttr), pos)});
			case "password_field_tag":
				rejectChildren(name, children, pos);
				var fieldName = requireAttrValue(attrs, "name", pos);
				var value = attrValue(attrs, "value");
				var fieldAttrs = attrsExcept(attrs, ["name", "value"]);
				macro @:pos(pos) rails.action_view.HtmlNode.PasswordFieldTag($fieldName, ${value == null ? absent : value},
					${mkArray(fieldAttrs.map(mkAttr), pos)});
			case "hidden_field_tag":
				rejectChildren(name, children, pos);
				var fieldName = requireAttrValue(attrs, "name", pos);
				var value = attrValue(attrs, "value");
				var fieldAttrs = attrsExcept(attrs, ["name", "value"]);
				macro @:pos(pos) rails.action_view.HtmlNode.HiddenFieldTag($fieldName, ${value == null ? absent : value},
					${mkArray(fieldAttrs.map(mkAttr), pos)});
			case "file_field_tag":
				rejectChildren(name, children, pos);
				var fieldName = requireAttrValue(attrs, "name", pos);
				var fieldAttrs = attrsExcept(attrs, ["name"]);
				macro @:pos(pos) rails.action_view.HtmlNode.FileFieldTag($fieldName, ${mkArray(fieldAttrs.map(mkAttr), pos)});
			case "text_area_tag":
				var fieldName = requireAttrValue(attrs, "name", pos);
				var contentAttr = attrValue(attrs, "content");
				var valueAttr = attrValue(attrs, "value");
				if (contentAttr != null && valueAttr != null) {
					UserCode.fail('Rails HHX <text_area_tag> accepts content=... or value=..., not both.', pos);
				}
				var content = contentAttr != null ? contentAttr : (valueAttr != null ? valueAttr : textChildExpr(children, pos));
				var fieldAttrs = attrsExcept(attrs, ["name", "content", "value"]);
				if (content == null && children.length > 0) {
					UserCode.fail('Rails HHX <text_area_tag> accepts only text/expression children when content=... or value=... is omitted.', pos);
					macro null;
				} else {
					macro @:pos(pos) rails.action_view.HtmlNode.TextAreaTag($fieldName, ${content == null ? absent : content},
						${mkArray(fieldAttrs.map(mkAttr), pos)});
				}
			case "check_box_tag":
				rejectChildren(name, children, pos);
				var fieldName = requireAttrValue(attrs, "name", pos);
				var value = attrValue(attrs, "value");
				var checked = attrValue(attrs, "checked");
				var fieldAttrs = attrsExcept(attrs, ["name", "value", "checked"]);
				macro @:pos(pos) rails.action_view.HtmlNode.CheckBoxTag($fieldName, ${value == null ? absent : value}, ${checked == null ? absent : checked},
					${mkArray(fieldAttrs.map(mkAttr), pos)});
			case "radio_button_tag":
				rejectChildren(name, children, pos);
				var fieldName = requireAttrValue(attrs, "name", pos);
				var value = requireAttrValue(attrs, "value", pos);
				var checked = attrValue(attrs, "checked");
				var fieldAttrs = attrsExcept(attrs, ["name", "value", "checked"]);
				macro @:pos(pos) rails.action_view.HtmlNode.RadioButtonTag($fieldName, $value, ${checked == null ? absent : checked},
					${mkArray(fieldAttrs.map(mkAttr), pos)});
			case "button_to":
				var url = requireAttrValue(attrs, "url", pos);
				var buttonAttrs = attrsExcept(attrs, ["text", "url"]);
				var explicitText = attrValue(attrs, "text");
				if (explicitText != null) {
					macro @:pos(pos) rails.action_view.HtmlNode.ButtonTo($explicitText, $url, ${mkArray(buttonAttrs.map(mkAttr), pos)});
				} else {
					var label = textChildExpr(children, pos);
					if (label != null) {
						macro @:pos(pos) rails.action_view.HtmlNode.ButtonTo($label, $url, ${mkArray(buttonAttrs.map(mkAttr), pos)});
					} else if (children.length > 0) {
						macro @:pos(pos) rails.action_view.HtmlNode.ButtonToBlock($url, ${mkArray(buttonAttrs.map(mkAttr), pos)}, ${mkArray(children, pos)});
					} else {
						UserCode.fail('Rails HHX <button_to> expects text/expression children, text="...", or nested markup children.', pos);
						macro null;
					}
				}
			case "partial":
				// `template=${CardView}` is short for `template=${Template.of(CardView)}`.
				var view = requireAttrValue(attrs, "template", pos);
				// The call has the position of the class, so an error does not add a line
				// that points at this file. The name `ofView` does not have it: an editor
				// would look for `rails` under the cursor, and not for that class.
				var ofView = macro rails.action_view.Template.ofView;
				var template = isTypePath(view) ? {expr: ECall(ofView, [view]), pos: view.pos} : view;
				var locals = requireAttrValue(attrs, "locals", pos);
				refusesOthers = true;
				warnIgnored(name, attrsExcept(attrs, ["template", "locals"]), children);
				macro @:pos(pos) rails.action_view.HtmlNode.Partial($template, $locals);
			case "component":
				var component = attrValue(attrs, "component");
				if (component != null) {
					var locals = requireAttrValue(attrs, "locals", pos);
					rejectAttrs(name, attrsExcept(attrs, ["component", "locals"]), pos);
					macro @:pos(pos) rails.action_view.H.componentRef($component, $locals, ${mkArray(children, pos)});
				} else {
					var template = requireAttrValue(attrs, "template", pos);
					var locals = requireAttrValue(attrs, "locals", pos);
					var slot = requireAttrValue(attrs, "slot", pos);
					rejectAttrs(name, attrsExcept(attrs, ["template", "locals", "slot"]), pos);
					macro @:pos(pos) rails.action_view.HtmlNode.Component($template, $locals, $slot, ${mkArray(children, pos)});
				}
			case "csrf_meta_tags":
				rejectChildren(name, children, pos);
				rejectAttrs(name, attrs, pos);
				macro @:pos(pos) rails.action_view.HtmlNode.CsrfMetaTags;
			case "csp_meta_tag":
				rejectChildren(name, children, pos);
				rejectAttrs(name, attrs, pos);
				macro @:pos(pos) rails.action_view.HtmlNode.CspMetaTag;
			case "stylesheet_link_tag":
				rejectChildren(name, children, pos);
				var stylesheet = requireAttrValue(attrs, "name", pos);
				var stylesheetAttrs = attrsExcept(attrs, ["name"]);
				macro @:pos(pos) rails.action_view.HtmlNode.StylesheetLinkTag($stylesheet, ${mkArray(stylesheetAttrs.map(mkAttr), pos)});
			case "javascript_importmap_tags":
				rejectChildren(name, children, pos);
				rejectAttrs(name, attrs, pos);
				macro @:pos(pos) rails.action_view.HtmlNode.JavascriptImportmapTags;
			case "turbo_stream_from":
				rejectChildren(name, children, pos);
				var stream = requireAttrValue(attrs, "stream", pos);
				rejectAttrs(name, attrsExcept(attrs, ["stream"]), pos);
				macro @:pos(pos) rails.action_view.HtmlNode.TurboStreamFrom($stream);
			case "turbo_frame":
				var id = requireAttrValue(attrs, "id", pos);
				var frameAttrs = attrsExcept(attrs, ["id"]);
				macro @:pos(pos) rails.action_view.HtmlNode.TurboFrame($id, ${mkArray(frameAttrs.map(mkAttr), pos)}, ${mkArray(children, pos)});
			case "rails_yield":
				rejectChildren(name, children, pos);
				rejectAttrs(name, attrs, pos);
				macro @:pos(pos) rails.action_view.HtmlNode.Yield;
			case "content_for":
				var slotName = requireAttrValue(attrs, "name", pos);
				rejectAttrs(name, attrsExcept(attrs, ["name"]), pos);
				macro @:pos(pos) rails.action_view.HtmlNode.ContentFor($slotName, ${mkArray(children, pos)});
			case "cache":
				var key = requireAttrValue(attrs, "key", pos);
				var options = attrsExcept(attrs, ["key"]);
				rejectUnknownAttrs(name, options, ["expiresIn", "raceConditionTtl"], pos);
				var fields = [
					for (option in options)
						{field: option.name, expr: requireAttrValue(attrs, option.name, pos)}
				];
				var carrier = fields.length == 0 ? macro null : {expr: EObjectDecl(fields), pos: pos};
				macro @:pos(pos) rails.action_view.HtmlNode.Cache($key, $carrier, ${mkArray(children, pos)});
			case "yield_content":
				rejectChildren(name, children, pos);
				var slotName = requireAttrValue(attrs, "name", pos);
				rejectAttrs(name, attrsExcept(attrs, ["name"]), pos);
				macro @:pos(pos) rails.action_view.HtmlNode.YieldContent($slotName);
			default:
				mkElement(name, namePos, attrs.map(mkAttr), children, pos);
		}
	}

	/** Makes RHX2074 an error. **/
	static inline final STRICT_MARKUP = "reflaxe_ruby_strict_markup";

	/**
		Reports the attributes and the children that `tag` has and the page will
		not have. A warning in 1.x, because such a view compiled without a message.
	**/
	function warnIgnored(tag:String, attrs:Array<RailsParsedAttr>, children:Array<Expr>):Void {
		if (attributesRead != null) {
			return;
		}
		function report(what:String, advice:String, pos:Position):Void {
			var text = RailsDiagnosticCodes.tag(RailsDiagnosticCodes.MARKUP_IGNORED) + "The page does not get " + what + ". " + advice;
			if (Context.defined(STRICT_MARKUP)) {
				UserCode.fail(text, pos);
			}
			TypingWarnings.warn(text + " Define " + STRICT_MARKUP + " to make this an error.", pos);
		}
		for (attr in attrs) {
			report('the attribute "${attr.name}" of <$tag>', "Write it on an element in the partial, or on an element around this tag.", attr.pos);
		}
		if (children.length > 0) {
			var advice = tag == "partial" ? "Pass it in locals, or use <component>, which has a slot." : "Rails prints this tag without content.";
			report('the content of <$tag>', advice, children[0].pos);
		}
	}

	function rejectAttrs(tagName:String, attrs:Array<RailsParsedAttr>, pos:Position):Void {
		refusesOthers = true;
		if (attrs.length > 0) {
			UserCode.fail('Rails HHX <' + tagName + '> does not accept attributes yet.', pos);
		}
	}

	function rejectUnknownAttrs(tagName:String, attrs:Array<RailsParsedAttr>, allowed:Array<String>, pos:Position):Void {
		refusesOthers = true;
		if (attributesRead != null) {
			// `<cache>` reads its options only when the tag has them.
			attributesRead = attributesRead.concat(allowed);
		}
		var known = new Map<String, Bool>();
		for (name in allowed) {
			known.set(name, true);
		}
		for (attr in attrs) {
			if (!known.exists(attr.name)) {
				UserCode.fail('Rails HHX <' + tagName + '> does not accept attribute "' + attr.name + '".', attr.pos);
			}
		}
	}

	function rejectChildren(tagName:String, children:Array<Expr>, pos:Position):Void {
		if (children.length > 0) {
			UserCode.fail('Rails HHX <' + tagName + '> must be self-closing.', pos);
		}
	}

	function attrsExcept(attrs:Array<RailsParsedAttr>, names:Array<String>):Array<RailsParsedAttr> {
		var skip = new Map<String, Bool>();
		for (name in names) {
			skip.set(name, true);
		}
		return [for (attr in attrs) if (!skip.exists(attr.name)) attr];
	}

	/**
		The scope argument of a record-bound form. Only the typer knows the model
		of the record, so `FormScopeMacro` derives a missing scope, or checks the
		one that the author wrote. An editor request gets the written scope as it
		is: the cursor can be in it.
	**/
	function recordScope(model:Expr, scope:Null<Expr>, pos:Position):Expr {
		if (scope != null && cursor != -1) {
			return scope;
		}
		var call = scope == null ? macro @:pos(startOf(pos)) rails.macros.FormScopeMacro.ofRecord($model) : macro @:pos(startOf(pos))
			rails.macros.FormScopeMacro.checked($model, $scope);
		return placeCallee(call, startOf(pos));
	}

	/** The attributes that say how to read a choice from a row. `FormChoicesMacro` checks them when Haxe knows the type of the rows. **/
	static final CHOICE_PARTS = ["value", "label", "group", "group_label"];

	function formChoices(tag:String, control:Expr, attrs:Array<RailsParsedAttr>, pos:Position):Expr {
		var field = requireAttrValue(attrs, "name", pos);
		var options = requireAttrValue(attrs, "options", pos);
		var parts:Array<ObjectField> = [];
		for (part in CHOICE_PARTS) {
			var value = attrValue(attrs, part);
			if (value != null) {
				parts.push({field: part, expr: value});
			}
		}
		var partsObject:Expr = {expr: EObjectDecl(parts), pos: pos};
		var many = tag == "collection_check_boxes"
			|| Lambda.exists(attrs, attr -> attr.name == "multiple" && !attr.kind.match(Static("false")));
		var others = mkArray(attrsExcept(attrs, ["name", "options"].concat(CHOICE_PARTS)).map(mkAttr), pos);
		var call = macro @:pos(startOf(pos)) rails.macros.FormChoicesMacro.node($v{tag}, $control, $field, $options, $partsObject, $v{many}, $others);
		return placeCallee(call, startOf(pos));
	}

	/** `[{label: ..., value: ...}, ...]`, which needs no type to read. An attribute such as `value` is an HTML attribute there, as in 1.0. **/
	static function isPairList(options:Expr):Bool {
		return switch (options.expr) {
			case EArrayDecl(values): !Lambda.exists(values, value -> !value.expr.match(EObjectDecl(_)));
			case _: false;
		}
	}

	/** A pair list that is empty or names a text as a value, so no value can be a number. The other lists need `FormChoicesMacro`. **/
	static function isTextList(options:Expr):Bool {
		return switch (options.expr) {
			case EArrayDecl([]): true;
			case EArrayDecl(values): isPairList(options) && Lambda.exists(values, namesText);
			case _: false;
		}
	}

	static function namesText(pair:Expr):Bool {
		return switch (pair.expr) {
			case EObjectDecl(fields): Lambda.exists(fields, field -> field.field == "value"
					&& field.expr.expr.match(EConst(CString(_, _))));
			case _: false;
		}
	}

	/** True for `CardView` and `views.CardView`: the short form of a template. **/
	static function isTypePath(expr:Expr):Bool {
		return switch (expr.expr) {
			case EParenthesis(inner): isTypePath(inner);
			case EConst(CIdent(name)) | EField(_, name): ~/^[A-Z]/.match(name);
			case _: false;
		}
	}

	function requireAttrValue(attrs:Array<RailsParsedAttr>, name:String, pos:Position):Expr {
		var found = attrValue(attrs, name);
		if (found != null) {
			return found;
		}
		if (attributesRead != null) {
			return absent;
		}
		UserCode.fail('Rails HHX <' + name + '> attribute is required here.', pos);
		return macro null;
	}

	function attrValue(attrs:Array<RailsParsedAttr>, name:String):Null<Expr> {
		attributesRead?.push(name);
		for (attr in attrs) {
			if (attr.name == name) {
				return attrValueExpr(attr);
			}
		}
		return null;
	}

	function attrValueOrTextChildren(attrs:Array<RailsParsedAttr>, children:Array<Expr>, tagName:String, pos:Position):Expr {
		var text = attrValue(attrs, "text");
		if (text != null) {
			return text;
		}
		var childValue = textChildExpr(children, pos);
		if (childValue != null) {
			return childValue;
		}
		UserCode.fail('Rails HHX <' + tagName + '> expects a text="..." attribute or text/expression children.', pos);
		return macro null;
	}

	function attrValueExpr(attr:RailsParsedAttr):Expr {
		return switch (attr.kind) {
			case Static(value):
				macro @:pos(attr.pos) $v{value};
			case Bool:
				macro @:pos(attr.pos) true;
			case ExprValue(value):
				value;
		}
	}

	/**
		The text of `children` as one String expression for a tag that takes a
		label, or null when a child is markup.

		White space before the first part and after the last one is layout and is
		dropped. Between two parts it is text, as in `${first} ${last}`: a line
		break with its indentation is one space, which is what a browser shows for
		it, and other white space stays as it is.
	**/
	function textChildExpr(children:Array<Expr>, pos:Position):Null<Expr> {
		var parts:Array<Expr> = [];
		var staticOnly = true;
		var gap:Null<Expr> = null;
		function add(part:Expr):Void {
			if (gap != null && parts.length > 0) {
				parts.push(gap);
			}
			gap = null;
			parts.push(part);
		}
		for (child in children) {
			switch (child.expr) {
				case ECall(fn, params):
					if (isHtmlNodeCtor(fn, "Text") && params.length == 1) {
						switch (params[0].expr) {
							case EConst(CString(value, _)):
								if (StringTools.trim(value).length > 0) {
									add({expr: EConst(CString(value, null)), pos: params[0].pos});
								} else {
									gap = {expr: EConst(CString(~/[\r\n]/.match(value) ? " " : value, null)), pos: params[0].pos};
								}
							default:
								return null;
						}
					} else if (isHtmlNodeCtor(fn, "ExprText") && params.length == 1) {
						staticOnly = false;
						add(params[0]);
					} else {
						return null;
					}
				default:
					return null;
			}
		}
		if (parts.length == 0) {
			return null;
		}
		if (staticOnly) {
			var out = "";
			for (part in parts) {
				switch (part.expr) {
					case EConst(CString(value, _)):
						out += value;
					default:
				}
			}
			return macro @:pos(span(parts[0].pos, parts[parts.length - 1].pos)) $v{StringTools.trim(out)};
		}
		// A chain that starts with a String joins text. Without one, Haxe would add
		// the first two Ints of `${done}${total} items`.
		var acc:Expr = parts[0];
		if (parts.length > 1 && !acc.expr.match(EConst(CString(_, _)))) {
			acc = {expr: EBinop(OpAdd, {expr: EConst(CString("", null)), pos: startOf(acc.pos)}, acc), pos: acc.pos};
		}
		for (part in parts.slice(1)) {
			acc = {expr: EBinop(OpAdd, acc, part), pos: span(acc.pos, part.pos)};
		}
		return acc;
	}

	function isHtmlNodeCtor(expr:Expr, name:String):Bool {
		return switch (expr.expr) {
			case EField(_, fieldName):
				fieldName == name;
			case EMeta(_, inner) | EParenthesis(inner):
				isHtmlNodeCtor(inner, name);
			default:
				false;
		}
	}
}
#end
