// Compile-time regression fixture: a long chain of Array calls that the
// compiler does not lower specially.
//
// Demonstrates: sixteen chained `pop()` calls on a nested `Array`. `pop` is
// not one of the Array members with their own lowering, so each link is an
// ordinary Ruby method call.
// Type safety: every link is an ordinary Haxe `Array` method on a typed
// nested Array, so a call on a non-Array result fails in Haxe before any Ruby
// is emitted. No `Dynamic`, `cast`, or reflection is involved.
// IntelliSense: editors should offer the normal `Array` members after each
// link, because each call returns the next nested `Array`.
// Ruby output: one `a.pop.pop...` expression in `main.rb` in which the
// receiver appears exactly once.
//
// Why this exists: the special-call matchers once lowered the receiver of an
// Array call before they checked the member name, and `compileExpr` offers a
// call to them twice. A link that no matcher claimed therefore lowered its
// receiver three times, and compile time grew as 3^n with the chain length:
// twelve links took about three minutes. The snapshot lane compiles this file,
// so a return of that behavior shows up as a CI timeout instead of a slow
// build in a user project.
typedef Depth4 = Array<Array<Array<Array<Int>>>>;
typedef Depth8 = Array<Array<Array<Array<Depth4>>>>;
typedef Depth12 = Array<Array<Array<Array<Depth8>>>>;
typedef Depth16 = Array<Array<Array<Array<Depth12>>>>;

class Main {
	static function main():Void {
		var nested:Depth16 = [[[[[[[[[[[[[[[[7]]]]]]]]]]]]]]]];
		Sys.println(innermost(nested));
	}

	// The chain lives in its own function so that the receiver is a parameter
	// and Haxe cannot fold any link before the Ruby compiler sees it.
	static function innermost(a:Depth16):Int {
		return a.pop()
			.pop()
			.pop()
			.pop()
			.pop()
			.pop()
			.pop()
			.pop()
			.pop()
			.pop()
			.pop()
			.pop()
			.pop()
			.pop()
			.pop()
			.pop();
	}
}
