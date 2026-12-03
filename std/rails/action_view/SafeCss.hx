package rails.action_view;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr;
#end

/**
	CSS declaration list that Rails HHX accepts in a `style=${...}` attribute.

	Rails HTML-escapes `<%= value %>`, which does not stop CSS injection: a
	value such as `red; background: url(//evil.example/?leak)` stays valid CSS
	after escaping. RailsHx therefore accepts only a string literal or a
	`SafeCss` in a `style` attribute.

	There is no implicit conversion from `String`. The constructors are macros
	that expand in place to compiler-erased carrier calls (see
	`TrustedValueFragments`), so no RailsHx runtime object exists in the
	generated app.
**/
abstract SafeCss(String) to String {
	/**
		Typed declaration builder: `SafeCss.declarations({width: locals.width,
		backgroundColor: locals.color, "--accent": locals.accent})`.

		The property names are checked here, at compile time. An unquoted
		camelCase field name becomes kebab-case (`backgroundColor` becomes
		`background-color`); a quoted name is used as written. Each value is
		filtered when Rails renders the template: the generated Ruby keeps a
		value made only of ASCII letters, digits, `_`, space, and `.,%+-#`, and
		renders an empty value otherwise. An empty value makes the declaration
		invalid, so the browser ignores it. Functions such as `url(...)` and
		`calc(...)`, quotes, `:`, `;`, and `\` never pass the filter.
	**/
	public static macro function declarations(pairs:Expr):Expr {
		var fields = switch (pairs.expr) {
			case EObjectDecl(fields) if (fields.length > 0): fields;
			case _:
				Context.error("SafeCss.declarations expects a non-empty object literal of CSS properties, such as {width: value, backgroundColor: color}.",
					pairs.pos);
		}
		var css:Null<Expr> = null;
		var seen:Array<String> = [];
		for (index in 0...fields.length) {
			var field = fields[index];
			var property = field.quotes == Quoted ? field.field : ~/[A-Z]/g.map(field.field, upper -> "-" + upper.matched(0).toLowerCase());
			if (!~/^(--[a-zA-Z0-9_-]+|-?[a-z][a-z0-9-]*)$/.match(property)) {
				Context.error('SafeCss.declarations property "$property" is not a CSS property name. Use a camelCase field (backgroundColor), a quoted kebab-case name ("background-color"), or a quoted custom property ("--accent").',
					field.expr.pos);
			}
			if (seen.indexOf(property) != -1) {
				Context.error('SafeCss.declarations sets the CSS property "$property" twice.', field.expr.pos);
			}
			seen.push(property);
			var prefix = (index == 0 ? "" : " ") + property + ": ";
			var value = field.expr;
			var piece = macro @:pos(value.pos) $v{prefix} + rails.action_view.TrustedValueFragments.cssValue($value) + ";";
			css = css == null ? piece : macro @:pos(pairs.pos) $css + $piece;
		}
		return macro @:pos(pairs.pos) rails.action_view.TrustedValueFragments.css($css);
	}

	/**
		Explicit escape hatch: marks `value` as reviewed CSS without any check.
		Use it only for CSS text that no user can influence.
	**/
	public static macro function unchecked(value:ExprOf<String>):Expr {
		return macro @:pos(value.pos) rails.action_view.TrustedValueFragments.css($value);
	}
}
