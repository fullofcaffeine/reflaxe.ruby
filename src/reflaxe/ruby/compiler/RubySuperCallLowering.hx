package reflaxe.ruby.compiler;

import reflaxe.ruby.ast.RubyAST.RubyCallArgument;
import reflaxe.ruby.ast.RubyAST.RubyExpr;

/**
	Owns the Ruby shape of a Haxe `super.method(...)` call that names a method
	other than the one that is running.

	Ruby `super` always calls the superclass version of the current method, so
	it cannot express `super.other()` inside `over`. A plain `other()` would
	dispatch to the override of the running object. The shape built here is the
	one a Ruby author writes for this case:

	```ruby
	Base.instance_method(:other).bind_call(self, argument)
	```

	`instance_method` reads the method as the superclass sees it (its own or an
	inherited one) and `bind_call` runs it on `self` with no intermediate Method
	object. Keywords and a block pass through `bind_call` unchanged, so the
	argument list is the one already built for the `super(...)` form.
**/
class RubySuperCallLowering {
	/**
		Rewrites the `super(...)` call built for a same-method forward into a call
		of `rubyName` as defined for `superclass`. Any other expression is returned
		unchanged.
	**/
	public static function crossMethod(superclass:RubyExpr, rubyName:String, superCall:RubyExpr):RubyExpr {
		var unbound = RubyCall(superclass, "instance_method", [RubySymbol(rubyName)]);
		return switch (superCall) {
			case RubyCall(null, "super", args):
				RubyCall(unbound, "bind_call", [RubyLocal("self")].concat(args));
			case RubyCallableCall(null, "super", args, block):
				var withSelf:Array<RubyCallArgument> = [RubyPositionalArgument(RubyLocal("self"))];
				RubyCallableCall(unbound, "bind_call", withSelf.concat(args), block);
			case _:
				superCall;
		}
	}
}
