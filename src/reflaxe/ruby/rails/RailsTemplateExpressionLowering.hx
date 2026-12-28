package reflaxe.ruby.rails;

#if (macro || reflaxe_runtime)
import haxe.macro.Context;
import haxe.macro.Expr.Position;
import haxe.macro.Type;
import haxe.macro.Type.TypedExpr;
import haxe.macro.TypeTools;
import reflaxe.ruby.ast.RubyAST.RubyExpr;
import reflaxe.ruby.ast.RubyASTPrinter;
import reflaxe.ruby.ast.RubyRuntimePlan.RubyRuntimeHelper;
import reflaxe.ruby.ast.RubyStringLiteral;
import reflaxe.ruby.compiler.RubyEqualityLowering;
import reflaxe.ruby.compiler.RubyErasedTypeUses;
import reflaxe.ruby.compiler.RubyMetadataLiterals.fieldAccessRawName;
import reflaxe.ruby.compiler.RubyPlaceLowering.RubyPlaceRuntime;
import reflaxe.ruby.compiler.RubySpecialCalls.RubyMemberOperands;
import reflaxe.ruby.compiler.RubyStringConcatSemantics;
import reflaxe.ruby.compiler.RubyMetadataLiterals.unwrapTypedExpr as unwrap;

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
	- String and Array members. Haxe `toUpperCase` is Ruby `upcase`, and the
	  snake_case name `to_upper_case` is no Ruby method. `coreCall` prints the
	  lowering that ordinary code uses (`RubySpecialCalls.memberCall`).
	- Members of an untyped value whose Haxe name Ruby does not have. `untypedCall`
	  prints the lookup by name that ordinary code uses.
	- An object that has only Haxe text. `shown` prints that text.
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
				case TCall({expr: TField(_, FStatic(owner, field))}, [inner]) if (isStdString(owner, field)):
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
		Prints a String or Array member call, or `String.fromCharCode`, with the
		lowering of ordinary code, or returns null for every other call.

		`print` gives an operand as template Ruby, and `lower` is
		`RubySpecialCalls.memberCall`. The result is a plain Ruby String, Array,
		or number and never an `html_safe` buffer, so `<%= ... %>` escapes it as
		it escapes the receiver.
	**/
	public static function coreCall(expr:TypedExpr, print:TypedExpr->RailsTemplateCode,
			lower:(callee:TypedExpr, params:Array<TypedExpr>, operands:RubyMemberOperands) -> Null<RubyExpr>):Null<RailsTemplateCode> {
		return switch (expr.expr) {
			case TCall(callee = {expr: TField(target, access)}, params) if (!isPlainSlice(access, params)):
				var operand = value -> printedOperand(value, print(value));
				var lowered = RailsTranslationCalls.call(callee, params, operand,
					true) ?? lower(callee, params, {compile: operand, print: value -> print(value).argument(), block: null});
				lowered == null ? null : RailsTemplateCode.ruby(lowered);
			case _: null;
		}
	}

	/** `tags.slice(0, 3)`: Haxe reads a start and an end, Ruby a start and a length, and from 0 they are the same number. **/
	static function isPlainSlice(access:FieldAccess, params:Array<TypedExpr>):Bool {
		return fieldAccessRawName(access) == "slice" && switch ([for (param in params) unwrap(param).expr]) {
			case [TConst(TInt(0)), TConst(TInt(end))]: end >= 0;
			case _: false;
		}}

	/**
		Members of a Haxe String or Array that no Ruby String, Array, or Hash has
		under that name. On an untyped value, the direct Ruby call of any other
		member can be right (`slice` of a Hash, `split` of a String), so it stays.
	**/
	static final MEMBERS_WITHOUT_RUBY_NAME = [
		"charAt",
		"charCodeAt",
		"contains",
		"copy",
		"indexOf",
		"lastIndexOf",
		"resize",
		"splice",
		"substr",
		"substring",
		"toLowerCase",
		"toString",
		"toUpperCase"
	];

	/**
		A call of a String or Array member on a value without a static type, with
		the lookup by name of ordinary code, or null for every other call. The
		value decides at run time, so a Ruby object with such a method keeps it.
	**/
	public static function untypedCall(target:TypedExpr, access:FieldAccess, params:Array<TypedExpr>, print:TypedExpr->RailsTemplateCode,
			runtime:RubyPlaceRuntime):Null<RailsTemplateCode> {
		var name = fieldAccessRawName(access);
		if (!MEMBERS_WITHOUT_RUBY_NAME.contains(name)) {
			return null;
		}
		var operand = value -> printedOperand(value, print(value));
		return RailsTemplateCode.ruby(RubyCall(runtime(RubyRuntimeHelper.CalledField,
			[operand(target), RubyString(name), RubyInt(Std.string(params.length))]), "call",
			[for (param in params) operand(param)]));
	}

	/**
		`code` for a place that prints `expr`. An instance of a Haxe class and an
		enum value have no Ruby text, only `#<Views::Name>`, so Haxe gives it. A
		null value still prints nothing, as every nil does in a template.

		The block parameter hides no local that the value reads: Ruby evaluates
		the receiver first. A `Date` needs no such call, because `HxDate` has
		`to_s`, and the value can be a Ruby time.
	**/
	public static function shown(expr:TypedExpr, code:RailsTemplateCode, runtime:RubyPlaceRuntime):RailsTemplateCode {
		return RubyEqualityLowering.hasOnlyHaxeText(expr.t) ? haxeText(code, runtime) : code;
	}

	/**
		The text of `value` where a part of a view joins it to a String and the
		ordinary compiler lowers that part: a function, a nested ternary, or a block.
		`code` is the lowered value. Null has no text, as in the rest of a view, and
		every other value has its Haxe text.
	**/
	public static function textOf(value:TypedExpr, code:RubyExpr, runtime:RubyPlaceRuntime):RubyExpr {
		return switch (Context.followWithAbstracts(value.t)) {
			case TInst(_.toString() => "String", _) | TAbstract(_.toString() => "Int" | "Bool", _): RubyMember(code, "to_s");
			case _: haxeText(RailsTemplateCode.ruby(code), runtime).followedBy(".to_s").node();
		}
	}

	static function haxeText(code:RailsTemplateCode, runtime:RubyPlaceRuntime):RailsTemplateCode {
		return code.followedBy("&.then { |value| " + RubyASTPrinter.printEmbeddedExpr(runtime(RubyRuntimeHelper.Stringify, [RubyLocal("value")])) + " }");
	}

	/**
		An operand of `coreCall` or of an operator as an expression node. A template local is a
		`RubyLocal`, which a lowering may read again inside a block. For every
		other node, `RubyASTPrinter` writes the parentheses that a receiver needs:
		`(a + b).method`, not `a + b.method`.
	**/
	public static function printedOperand(value:TypedExpr, code:RailsTemplateCode):RubyExpr {
		var name = code.argument();
		return switch (unwrap(value).expr) {
			case TLocal(_) | TField({expr: TLocal(_)}, _) if (~/^[a-z_][A-Za-z0-9_]*$/.match(name)): RubyLocal(name);
			// The shift lowering computes a literal count at compile time.
			case TConst(TInt(value)): RubyInt(Std.string(value));
			case _: code.node();
		}
	}

	/** `Std.string(value)`, which a template prints as `value.to_s`. **/
	public static function isStdString(owner:Ref<ClassType>, field:Ref<ClassField>):Bool {
		return owner.toString() == "Std" && field.get().name == "string";
	}

	/** True for `StreamName.named(text)` and `StreamTarget.named(text)`. Both types are the text itself in Ruby. **/
	public static function isTurboName(owner:Ref<ClassType>, field:Ref<ClassField>):Bool {
		return field.toString() == "named" && [
			"rails.turbo._StreamName.StreamName_Impl_",
			"rails.turbo._StreamTarget.StreamTarget_Impl_"
		].contains(owner.toString());
	}

	/** `Date.now()`, which a template prints as `Time.now`: the Rails date helpers want a Ruby time. **/
	public static function isDateNow(owner:Ref<ClassType>, field:Ref<ClassField>):Bool {
		return owner.toString() == "Date" && field.get().name == "now";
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

		A call that survives helper inlining needs a real receiver. Record its
		position for Rails artifact and dropped-facade diagnostics too.
	**/
	public static function rejectUnemittedCall(owner:ClassType, field:ClassField, returns:Type, pos:Position):Bool {
		var call = (owner.pack.length == 0 ? "" : owner.pack.join(".") + ".") + owner.name + "." + field.name;
		if (isMarkupType(returns)) {
			Context.error('Rails HHX cannot print the result of $call inside a text or attribute expression: it returns compile-time markup, not a Ruby value. Call it as a direct child of an element, where a static view helper that returns HtmlNode is lowered into the template.',
				pos);
			return true;
		}
		if (RubyErasedTypeUses.isCompileTimeOnly(owner)) {
			Context.error('Rails HHX cannot print the call $call inside a template expression: the type is compile-time-only (@:rubyNoEmit), so the generated ERB would call a constant that Rails does not have. Use an HHX tag, a static view helper of the template class, a typed extern for the Rails helper, or pass the value as a typed local.',
				pos);
			return true;
		}
		RubyErasedTypeUses.requireClass(owner, StaticMember, pos);
		return false;
	}

	/**
		A read of `rails.action_view.FlashMessages`, the Rails flash as a view uses
		it. `RailsStaticReferenceLowering` owns the Ruby of each function.
	**/
	public static function flash(typeName:String, field:String):RailsTemplateCode {
		var read = RailsStaticReferenceLowering.token(typeName, field);
		return switch (read) {
			case RubyBinary(op, left, right): RailsTemplateCode.binary(op, RailsTemplateCode.ruby(left), RailsTemplateCode.ruby(right), false);
			case _: RailsTemplateCode.ruby(read);
		}
	}

	static function isMarkupType(type:Type):Bool {
		return switch (TypeTools.follow(type)) {
			case TEnum(ref, _): ref.toString() == "rails.action_view.HtmlNode" || ref.toString() == "rails.action_view.HtmlAttr";
			case _: false;
		}
	}
}
#end
