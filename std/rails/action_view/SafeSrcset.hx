package rails.action_view;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr;
#end

/**
	Image candidate list that Rails HHX accepts in a `srcset=${...}` or
	`imagesrcset=${...}` attribute.

	A `srcset` value is a comma-separated list of URLs with descriptors. A
	plain `String` could add candidates that point anywhere, so RailsHx accepts
	only a string literal or a `SafeSrcset` there.

	There is no implicit conversion from `String`. The constructors are macros
	that expand in place to compiler-erased carrier calls (see
	`TrustedValueFragments`), so no RailsHx runtime object exists in the
	generated app.
**/
abstract SafeSrcset(String) to String {
	/**
		Typed candidate builder:
		`SafeSrcset.candidates([{url: SafeUrl.checked(small), descriptor: "1x"},
		{url: "/images/large.png", descriptor: "2x"}])`.

		Each `url` is a string literal or a `SafeUrl`; Haxe rejects a plain
		`String`. Each `descriptor` is a literal width (`480w`) or density
		(`2x`, `1.5x`). The generated Ruby percent-encodes whitespace and commas
		in each non-literal URL, so one URL cannot turn into a second candidate.
	**/
	public static macro function candidates(list:Expr):Expr {
		var items = switch (list.expr) {
			case EArrayDecl(items) if (items.length > 0): items;
			case _:
				Context.error("SafeSrcset.candidates expects a non-empty array literal of {url: ..., descriptor: \"2x\"} objects.", list.pos);
		}
		var srcset:Null<Expr> = null;
		for (index in 0...items.length) {
			var item = items[index];
			var url:Null<Expr> = null;
			var descriptor:Null<String> = null;
			switch (item.expr) {
				case EObjectDecl(fields):
					for (field in fields) {
						switch (field.field) {
							case "url":
								url = field.expr;
							case "descriptor":
								descriptor = switch (field.expr.expr) {
									case EConst(CString(value, _)) if (~/^[0-9]+(\.[0-9]+)?[wx]$/.match(value)): value;
									case _:
										Context.error("SafeSrcset.candidates descriptor must be a string literal width or density, such as \"480w\" or \"2x\".",
											field.expr.pos);
								}
							case other:
								Context.error('SafeSrcset.candidates does not know the field "$other"; use url and descriptor.', field.expr.pos);
						}
					}
				case _:
			}
			if (url == null || descriptor == null) {
				Context.error("SafeSrcset.candidates expects each candidate as {url: ..., descriptor: \"2x\"}.", item.pos);
			}
			var urlExpr = switch (url.expr) {
				case EConst(CString(value, _)):
					if (value == "" || ~/[\s,]/.match(value) || ~/^(javascript|vbscript):/i.match(value)) {
						Context.error("SafeSrcset.candidates literal url must be a non-empty URL without whitespace, commas, or a script scheme.", url.pos);
					}
					url;
				case _:
					macro @:pos(url.pos) rails.action_view.TrustedValueFragments.srcsetUrl($url);
			}
			var suffix = " " + descriptor;
			var piece = index == 0 ? (macro @:pos(item.pos) $urlExpr + $v{suffix}) : (macro @:pos(item.pos) ", " + $urlExpr + $v{suffix});
			srcset = srcset == null ? piece : macro @:pos(list.pos) $srcset + $piece;
		}
		return macro @:pos(list.pos) rails.action_view.TrustedValueFragments.srcset($srcset);
	}

	/**
		Explicit escape hatch: marks `value` as a reviewed candidate list without
		any check. Use it only for values that no user can influence.
	**/
	public static macro function unchecked(value:ExprOf<String>):Expr {
		return macro @:pos(value.pos) rails.action_view.TrustedValueFragments.srcset($value);
	}
}
