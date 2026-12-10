package views;

import rails.action_view.HtmlNode;

typedef TemplateNamesLocals = {
	var quantities:Array<Int>;
	var codes:Array<String>;
	var limit:Int;
	var depth:Int;
}

// Ruby local names in template code that the ordinary compiler lowers.
//
// The template printer gives each closure below to the ordinary compiler,
// and the printed Ruby lands in an ERB tag. The compiled template is one Ruby
// method, so a closure shares its locals with the partial. Each paragraph
// guards one naming rule; verify.rb renders the partial and compares it with
// the Haxe interpreter:
//
// - `inline-temp`: inlining `pairs` binds its argument to a new local that
//   Haxe also calls `quantity`. Ruby must keep the two names apart
//   (`quantity__hx1`). Merged, the closure would reassign its parameter
//   before `quantity * 3`.
// - `closure-local` and `limit`: the closure's own `limit` must not take the
//   name of the partial local `limit`, or the closure would overwrite it and
//   `limit` would print 600.
// - `literal`: a string literal is data. Its `__hx1` stays as written.
// - `over-limit`: `locals.limit` inside a closure is the partial local
//   `limit`, as it is in a printed value. There is no Ruby `locals` object.
// - `countdown`: a recursive local function keeps its local, because the
//   function calls itself through it.

@:railsTemplate("inventory/_names")
@:railsTemplateAst("render")
class TemplateNamesView {
	static inline function pairs(quantity:Int):Int {
		return quantity + quantity;
	}

	public static function render(locals:TemplateNamesLocals):HtmlNode {
		return <section id="names">
			<if ${Lambda.exists(locals.quantities, quantity -> pairs(quantity + 1) > quantity * 3)}>
				<p id="inline-temp">small</p>
			</if>
			<if ${Lambda.exists(locals.quantities, quantity -> {
				var limit = quantity * 100;
				limit > 500;
			})}>
				<p id="closure-local">large</p>
			</if>
			<p id="limit">${locals.limit}</p>
			<if ${Lambda.exists(locals.codes, code -> code == "draft__hx1")}>
				<p id="literal">draft</p>
			</if>
			<if ${Lambda.exists(locals.quantities, quantity -> quantity > locals.limit)}>
				<p id="over-limit">over</p>
			</if>
			<p id="countdown">${({
				function countdown(n:Int):String
					return n <= 0 ? "go" : n + " " + countdown(n - 1);
				countdown;
			})(locals.depth)}</p>
		</section>;
	}
}
