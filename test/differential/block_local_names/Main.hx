// Differential fixture: the Ruby names of the locals that the compiler makes inside a block: the block value and keyword carrier that a
// method-value adapter takes from `*haxe_args` (`callable_block`, `keyword_options`).
//
// A Ruby local that a block assigns first, while no outer local with the name is visible, is a new variable of that block, so these
// locals take their plain name again once an earlier block that had it has ended. They never take a name that an outer local, an
// enclosing block parameter, or a local of an enclosing block still has: such a local would be the outer variable, and the adapter
// would overwrite it (`RubyLocalNames.blockLocal`). Each case prints the values that a wrong name would change. The
// `block_local_names` snapshot pins the names. For bead haxe_ruby-xq5l.23.
typedef Labels = {
	var prefix:String;
	@:optional var suffix:Null<String>;
}

class Callables {
	@:rubyBlockArg
	public static function decorate(value:Int, block:Int->String):String {
		return block(value);
	}

	@:rubyKwargs
	public static function label(options:Labels):String {
		return options.prefix + (Reflect.hasField(options, "suffix") ? ":" + Std.string(options.suffix) : ":missing");
	}

	@:rubyKwargs
	@:rubyBlockArg
	public static function compose(options:Labels, block:String->String):String {
		return block(label(options));
	}
}

class Main {
	// Two sibling adapters: both use the plain names.
	static function siblings():String {
		var first = Callables.decorate;
		var second = Callables.compose;
		return first(1, value -> "first" + value) + " " + second({prefix: "second"}, text -> text + "!");
	}

	// Haxe locals whose Ruby names are `callable_block` and `keyword_options`, declared before the adapter and read after it runs:
	// the adapter keeps the `__hx<N>` names, so it does not overwrite them.
	static function outerLocalsFirst():String {
		var callableBlock = "outer block";
		var keywordOptions = "outer options";
		var adapter = Callables.compose;
		var made = adapter({prefix: "made", suffix: "s"}, text -> text + "?");
		return made + " " + callableBlock + " " + keywordOptions;
	}

	// The same locals declared after the adapter: the adapter keeps its plain names, and the later locals get their own.
	static function outerLocalsAfter():String {
		var adapter = Callables.decorate;
		var made = adapter(2, value -> "after" + value);
		var callableBlock = "later block";
		var again = adapter(3, value -> callableBlock + value);
		return made + " " + again + " " + callableBlock;
	}

	// An adapter made inside a lambda whose parameter has the Ruby name `callable_block`, which the adapter's block value would
	// otherwise overwrite before the lambda reads it.
	static function insideLambda():String {
		var run = (callableBlock:String) -> {
			var adapter = Callables.decorate;
			var made = adapter(4, value -> "inner" + value);
			return made + " " + callableBlock;
		};
		return run("parameter");
	}

	// An adapter in a loop body, made once per pass, and one in a nested lambda after it.
	static function inLoop():String {
		var out = [];
		var passes = [5, 6];
		for (i in passes) {
			var adapter = Callables.decorate;
			out.push(adapter(i, value -> "loop" + value));
		}
		var nested = () -> {
			var inner = Callables.compose;
			return inner({prefix: "nested"}, text -> text + "#");
		};
		out.push(nested());
		return out.join(",");
	}

	static function main() {
		Sys.println(siblings());
		Sys.println(outerLocalsFirst());
		Sys.println(outerLocalsAfter());
		Sys.println(insideLambda());
		Sys.println(inLoop());
	}
}
