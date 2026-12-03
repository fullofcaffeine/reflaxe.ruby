package reflaxe.ruby.rails;

#if (macro || reflaxe_runtime)
import haxe.macro.Context;
import haxe.macro.Expr.Position;
import haxe.macro.Type;
import haxe.macro.Type.TypedExpr;
import haxe.macro.TypeTools;
import reflaxe.ruby.ast.RubyStringLiteral;
import reflaxe.ruby.compiler.RubyStringConcatSemantics;

/**
	Value-level rules for a Haxe expression that `RubyCompiler` prints inside an
	ERB tag (`<%= ... %>`) of a `@:railsTemplateAst` body.

	The template printer writes Ruby text directly, so it does not pass through
	the ordinary expression lowering. This service owns the places where that
	shortcut would otherwise print Ruby that fails at render time:

	- String `+`. Ruby `String#+` raises TypeError for an Integer, `true`, or
	  nil operand, and Haxe converts each operand to text. `concat` prints the
	  whole chain as one interpolated Ruby string.
	- Compile-time markup. `HtmlNode`/`HtmlAttr` values (also written as `H.*`
	  calls) exist only in the compiler. `rejectMarkup` stops one from being
	  printed as a Ruby call on a constant that Rails does not have.
	- Static calls on a type that emits no Ruby. `rejectUnemittedCall` stops a
	  call whose receiver constant would be missing at render time.

	Every check is fail-closed: it reports a compile error and never guesses a
	Ruby shape. The sink rules for URLs and script text stay in
	`RailsTemplateSinkPolicy`, which reads the typed tree before this printing.
**/
class RailsTemplateExpressionLowering {
	/**
		Prints the String concatenation `expr` as one Ruby interpolated string.

		`print` prints an operand as template Ruby, and `literal` returns the
		text of an operand that is a compile-time string. Literal text goes
		through `RubyStringLiteral.quote`, so it stays inert. Each other operand
		becomes `#{operand}`.

		Interpolation calls `to_s`, which is the text that `<%= operand %>`
		shows for the same value. A template is Rails output (docs/profiles.md,
		"Text Of Values"): an Int, a Bool, and a String print as in Haxe, a nil
		operand prints as empty text, and a Float prints as Ruby does (`1.0`).
	**/
	public static function concat(expr:TypedExpr, print:TypedExpr->String, literal:TypedExpr->Null<String>):String {
		var out = new StringBuf();
		var text = new StringBuf();
		var hasText = false;
		// Adjacent literals are quoted as one piece, so text such as `"#" + "{x}"`
		// cannot join into a live `#{x}` after each half was escaped alone.
		function flushText():Void {
			if (hasText) {
				var quoted = RubyStringLiteral.quote(text.toString());
				out.add(quoted.substr(1, quoted.length - 2));
				text = new StringBuf();
				hasText = false;
			}
		}
		function visit(operand:TypedExpr):Void {
			var value = unwrap(operand);
			var literalText = literal(value);
			if (literalText != null) {
				text.add(literalText);
				hasText = true;
				return;
			}
			switch (value.expr) {
				case TBinop(OpAdd, lhs, rhs) if (RubyStringConcatSemantics.isConcat(lhs, rhs)):
					visit(lhs);
					visit(rhs);
				// Haxe wraps some operands in `Std.string`; interpolation already
				// gives the `to_s` text that the template prints for that call.
				case TCall({expr: TField(_, FStatic(owner, field))}, [inner]) if (owner.toString() == "Std" && field.get().name == "string"):
					visit(inner);
				case _:
					var code = print(value);
					// An inlined view-helper argument arrives as `(name)` or
					// `("text")`. The interpolation braces already delimit a plain
					// name, and text with no escape or interpolation character is
					// its own Ruby value, so it joins the literal text.
					var plainText = ~/^\("([^"\\#%]*)"\)$/;
					if (plainText.match(code)) {
						text.add(plainText.matched(1));
						hasText = true;
					} else {
						flushText();
						out.add("#{" + (~/^\([A-Za-z0-9_.]+\)$/.match(code) ? code.substr(1, code.length - 2) : code) + "}");
					}
			}
		}
		visit(expr);
		flushText();
		return "\"" + out.toString() + "\"";
	}

	/**
		Reports an `HtmlNode`/`HtmlAttr` constructor that reached a text or
		attribute expression, and returns true so the caller can stop printing.
		Returns false for every other enum.
	**/
	public static function rejectMarkup(enumRef:Ref<EnumType>, ctor:EnumField, pos:Position):Bool {
		var enumName = enumRef.toString();
		if (enumName != "rails.action_view.HtmlNode" && enumName != "rails.action_view.HtmlAttr") {
			return false;
		}
		var shortName = enumName.substr("rails.action_view.".length);
		var helper = ctor.name.charAt(0).toLowerCase() + ctor.name.substr(1);
		Context.error('Rails HHX cannot print $shortName.${ctor.name} (H.$helper) inside a text or attribute expression: it is compile-time markup, not a Ruby value, so the generated ERB would call a constant that Rails does not have. '
			+ (shortName == "HtmlNode" ? "Write it as child markup: an HHX tag, or $"
				+ '{H.$helper(...)} as a direct child of an element.' : "Write it in the attribute list of an HHX tag."),
			pos);
		return true;
	}

	/**
		Reports a static call that the generic template fallback cannot print as
		working Ruby: the call returns compile-time markup, or its owner is a
		compile-time-only type (`@:rubyNoEmit`) with no native Ruby name.

		An extern class, a class with `@:native`, and a class that the compiler
		emits all have a Ruby constant, so their calls stay printable.
	**/
	public static function rejectUnemittedCall(owner:ClassType, field:ClassField, returns:Type, hasRubyReceiver:Bool, pos:Position):Bool {
		var call = (owner.pack.length == 0 ? "" : owner.pack.join(".") + ".") + owner.name + "." + field.name;
		if (isMarkupType(returns)) {
			Context.error('Rails HHX cannot print the result of $call inside a text or attribute expression: it returns compile-time markup, not a Ruby value. Call it as a direct child of an element, where a static view helper that returns HtmlNode is lowered into the template.',
				pos);
			return true;
		}
		if (!hasRubyReceiver) {
			Context.error('Rails HHX cannot print the call $call inside a template expression: the type is compile-time-only (@:rubyNoEmit), so the generated ERB would call a constant that Rails does not have. Use an HHX tag, a static view helper of the template class, a typed extern for the Rails helper, or pass the value as a typed local.',
				pos);
			return true;
		}
		return false;
	}

	/**
		`rails.action_view.FlashMessages` is an extern authoring facade, not a
		runtime Ruby class. Lowering it here keeps app HHX typed while emitting
		the same `flash[:alert]` / `flash[:notice]` reads a Rails view would use.
	**/
	public static function flashExpr(classType:ClassType, field:ClassField):Null<String> {
		if (classType.pack.join(".") != "rails.action_view" || classType.name != "FlashMessages") {
			return null;
		}
		return switch (field.name) {
			case "alert": "flash[:alert]";
			case "notice": "flash[:notice]";
			case "message": "flash[:alert] || flash[:notice]";
			case "hasMessage": "flash[:alert].present? || flash[:notice].present?";
			case "kind": "(flash[:alert].present? ? \"alert\" : \"notice\")";
			case _: null;
		}
	}

	static function isMarkupType(type:Type):Bool {
		return switch (TypeTools.follow(type)) {
			case TEnum(ref, _): ref.toString() == "rails.action_view.HtmlNode" || ref.toString() == "rails.action_view.HtmlAttr";
			case _: false;
		}
	}

	static function unwrap(expr:TypedExpr):TypedExpr {
		return switch (expr.expr) {
			case TMeta(_, inner) | TParenthesis(inner) | TCast(inner, _): unwrap(inner);
			case _: expr;
		}
	}
}
#end
