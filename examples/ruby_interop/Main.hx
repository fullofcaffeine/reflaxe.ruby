// Ruby interop example: call existing Ruby from typed Haxe.
//
// Demonstrates three kinds of Ruby boundary:
// - a RubyHx std facade for a Ruby library (`ruby.Json` for `JSON`);
// - a typed extern for a Ruby library that has no facade (`Shellwords`);
// - a typed extern for app-owned Ruby (`support/ruby_interop.rb`) with keyword
//   arguments, optional keywords, blocks, symbols, method values and `Kernel`.
// Mistake prevented: a misspelled keyword or Ruby method name, or a value of
// the wrong type, in a call to Ruby.
// In plain Ruby (general knowledge): `ArgumentError (missing keyword: :name)`
// or `NoMethodError` when the call runs.
// Negative fixtures: each file in `negative/` makes one such mistake and must
// fail to compile. `npm run test:ruby-interop` checks the error text:
// - `negative/KeywordTypo.hx` -> Object requires field name
// - `negative/MethodTypo.hx` -> Class<ShellWords> has no field splitt
//   (Suggestion: split)
// Type safety: inline and stored kwargs are checked by Haxe structural typing;
// `@:optional` plus field-level `@:native` keeps an optional Ruby label; block
// functions and method values have typed parameters.
// Symbols: a String passed where `ruby.Symbol` is expected becomes a real
// Ruby Symbol (`:ready`, or `value.to_sym` for a runtime String), the same as
// `Symbol.of(...)`.
// IntelliSense: editors should complete the facade and extern methods, the
// required and optional kwargs, block signatures, and `Kernel` helpers, with
// the Haxe names; `@:native` keeps the Ruby names in the output.
// Ruby output: direct `JSON.generate`, `Shellwords.split` and `RubyInterop.*`
// calls with Ruby keyword and block syntax and `:symbol` literals, and no
// wrapper class for any extern. A captured method value alone becomes a small
// commented lambda that restores Ruby keywords and blocks when it is called.
// Ruby side: `support/ruby_interop.rb` is plain Ruby. To run the example by
// hand, compile it (examples/README.md), copy `support/` next to the output,
// and run `ruby out/ruby_interop/run.rb`.
import ruby.Json;
import ruby.Kernel;
import ruby.Symbol;

/** The JSON document this example sends to Ruby's `JSON.generate`. **/
typedef LibraryStats = {
	var name:String;
	var count:Int;
}

/**
	Ruby's `Shellwords` library, which RubyHx has no facade for. The extern
	declares only the two methods this example calls. `@:rubyRequire` emits
	`require "shellwords"`, and `@:native` maps the Haxe type name to the Ruby
	constant. The typed return value lets Haxe check `words[2]` as a String.
**/
@:rubyRequire("shellwords")
@:native("Shellwords")
extern class ShellWords {
	public static function split(line:String):Array<String>;

	public static function escape(word:String):String;
}

/** Keywords of `describe_optional`. Haxe `label` is the Ruby `label_text:`. **/
typedef DescribeOptions = {
	var name:String;
	var count:Int;

	@:optional
	@:native("label_text")
	var label:Null<String>;
}

/**
	Typed contract for the app-owned Ruby module in `support/ruby_interop.rb`.
	`@:rubyKwargs` passes the last object argument as Ruby keywords,
	`@:rubyBlockArg` passes the last function argument as a Ruby block, and
	method-level `@:native` gives each method its Ruby `snake_case` name.
**/
@:rubyRequireRelative("./support/ruby_interop")
@:native("RubyInterop")
extern class RubyInterop {
	@:rubyKwargs
	public static function describe(options:{name:String, count:Int}):String;

	@:native("describe_optional")
	@:rubyKwargs
	public static function describeOptional(options:DescribeOptions):String;

	@:native("describe_details")
	@:rubyKwargs
	public static function describeDetails(options:{name:String, tags:Array<Symbol>, count:Int}):String;

	@:rubyBlockArg
	public static function each(values:Array<Int>, block:Int->Void):Void;

	@:native("with_options")
	@:rubyKwargs
	@:rubyBlockArg
	public static function withOptions(values:Array<Int>, options:{prefix:String, tags:Array<Symbol>, count:Int}, block:Int->Void):Void;

	@:native("accept_symbol")
	public static function acceptSymbol(value:Symbol):String;
}

class Main {
	static function main() {
		// Std facade. `Json.generate` accepts any value, as Ruby's
		// `JSON.generate` does; the `LibraryStats` type of the local is what
		// checks the document's fields.
		var stats:LibraryStats = {name: "ruby", count: 2};
		Sys.println(Json.generate(stats));

		// Extern for a Ruby library without a facade.
		var words = ShellWords.split("deploy --tag 'release candidate'");
		Sys.println(words.length);
		Sys.println(words[2]);
		Sys.println(ShellWords.escape("two words"));

		// Keyword arguments: inline, with an optional label, stored in a
		// typed local, and through a captured method value.
		var count = 3;
		Sys.println(RubyInterop.describe({name: "interop", count: 3}));
		Sys.println(RubyInterop.describeOptional({name: "inline", count: 3}));
		Sys.println(RubyInterop.describeOptional({name: "labeled", count: 4, label: "typed"}));
		var stored:DescribeOptions = {name: "stored", count: 5, label: null};
		Sys.println(RubyInterop.describeOptional(stored));
		var describeValue = RubyInterop.describeOptional;
		Sys.println(describeValue({name: "captured", count: 6}));
		Sys.println(RubyInterop.describeDetails({name: "interop", tags: [Symbol.of("safe"), Symbol.of("typed")], count: count}));

		// Blocks: a direct call, a captured method value, and a block after
		// keyword arguments.
		RubyInterop.each([1, 2], function(value) {
			Sys.println(value);
		});
		var eachValue = RubyInterop.each;
		eachValue([3], value -> Sys.println(value));
		RubyInterop.withOptions([4, 5], {prefix: "interop", tags: [Symbol.of("block")], count: count}, function(value) {
			Kernel.print("interop=");
			Sys.println(value);
		});

		// Symbols: a plain name, a name that needs quoting in Ruby, and a
		// runtime String.
		Sys.println(RubyInterop.acceptSymbol(Symbol.of("ready")));
		Sys.println(RubyInterop.acceptSymbol(Symbol.of("#{literal}")));
		var dynamicSymbolName = "dynamic";
		Sys.println(RubyInterop.acceptSymbol(Symbol.of(dynamicSymbolName)));

		Kernel.puts("kernel");
	}
}
