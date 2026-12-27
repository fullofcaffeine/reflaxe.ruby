package reflaxe.ruby.naming;

class RubyNaming {
	static final RESERVED_KEYWORDS = [
		"BEGIN",
		"END",
		"alias",
		"and",
		"begin",
		"break",
		"case",
		"class",
		"def",
		"defined?",
		"do",
		"else",
		"elsif",
		"end",
		"ensure",
		"false",
		"for",
		"if",
		"in",
		"module",
		"next",
		"nil",
		"not",
		"or",
		"redo",
		"rescue",
		"retry",
		"return",
		"self",
		"super",
		"then",
		"true",
		"undef",
		"unless",
		"until",
		"when",
		"while",
		"yield"
	];

	/**
		Constants a compiled Haxe type must not take, at the root or in a package.

		A root type with one of these names would reopen the Ruby class or module
		(`class Comparable` raises TypeError at load; `class Queue` adds methods to
		Ruby's Queue). A type in a package would hide the Ruby constant from every
		other type in that package, because generated modules are nested and Ruby
		looks a constant up in the enclosing modules first: with `app.URI`
		compiled as `App::URI`, the `URI.encode_www_form_component` that
		`StringTools.urlEncode` emits inside `module App` would call the Haxe
		class. `toConstantName` adds a trailing underscore instead (`Queue_`).

		The list has three parts: the classes and modules Ruby 3.4 defines at
		boot (without `Math`, which Haxe `Math` extends on purpose), the standard
		library constants that this compiler, `std/`, or `runtime/hxruby` refer
		to, and the runtime's own constants. Add a name here when a lowering or a
		`@:native` std facade starts to refer to a new Ruby constant.
	**/
	static final RESERVED_CONSTANTS = [
		// Present before this list was extended (2026-12).
		"ARGF",
		"ARGV",
		"Array",
		"BasicObject",
		"Class",
		"Data",
		"Dir",
		"Encoding",
		"ENV",
		"Exception",
		"FalseClass",
		"File",
		"Float",
		"Hash",
		"Integer",
		"IO",
		"Kernel",
		"Module",
		"NilClass",
		"Numeric",
		"Object",
		"Proc",
		"Range",
		"Regexp",
		"String",
		"Struct",
		"Symbol",
		"Thread",
		"Time",
		"TrueClass",
		// Ruby core classes and modules defined at boot.
		"ArgumentError",
		"Binding",
		"ClosedQueueError",
		"Comparable",
		"Complex",
		"ConditionVariable",
		"EOFError",
		"EncodingError",
		"Enumerable",
		"Enumerator",
		"Errno",
		"Fiber",
		"FiberError",
		"FileTest",
		"FloatDomainError",
		"FrozenError",
		"GC",
		"IOError",
		"IndexError",
		"Interrupt",
		"KeyError",
		"LoadError",
		"LocalJumpError",
		"Marshal",
		"MatchData",
		"Method",
		"Mutex",
		"NameError",
		"NoMatchingPatternError",
		"NoMatchingPatternKeyError",
		"NoMemoryError",
		"NoMethodError",
		"NotImplementedError",
		"ObjectSpace",
		"Process",
		"Queue",
		"Ractor",
		"Random",
		"RangeError",
		"Rational",
		"Refinement",
		"RegexpError",
		"RubyVM",
		"RuntimeError",
		"ScriptError",
		"SecurityError",
		"Set",
		"Signal",
		"SignalException",
		"SizedQueue",
		"StandardError",
		"StopIteration",
		"SyntaxError",
		"SystemCallError",
		"SystemExit",
		"SystemStackError",
		"ThreadError",
		"ThreadGroup",
		"TracePoint",
		"TypeError",
		"UnboundMethod",
		"UncaughtThrowError",
		"UnicodeNormalize",
		"Warning",
		"ZeroDivisionError",
		// Standard library and hxruby runtime constants that generated code names.
		"CGI",
		"CSV",
		"Date",
		"DateTime",
		"FileUtils",
		"JSON",
		"Open3",
		"Pathname",
		"Tempfile",
		"URI",
		"Zlib",
		"HXRuby",
		"HxException",
		"HxDate",
		"HxMath"
	];

	/**
		Memo tables for the three name conversions that the compiler calls for
		almost every identifier it prints, and for `toSnakeCase`.

		Key: the Haxe name alone. Each conversion is a pure function of that
		string, so a hit returns exactly what a fresh computation would and no
		build setting can make an entry stale. `resetMemo` empties the tables at
		the start of each compile, so a compile server keeps nothing from the
		compile before, and `remember` empties them when they hold `MEMO_LIMIT`
		names, which bounds the memory of one very large build.
	**/
	static var localNames:Map<String, String> = [];

	static var methodNames:Map<String, String> = [];
	static var constantNames:Map<String, String> = [];
	static var snakeNames:Map<String, String> = [];
	static var memoEntries = 0;
	static inline final MEMO_LIMIT = 32768;

	/** Empties the name memo tables; the compiler calls this at the start of each build. **/
	public static function resetMemo():Void {
		localNames = [];
		methodNames = [];
		constantNames = [];
		snakeNames = [];
		memoEntries = 0;
	}

	static function remember(table:Map<String, String>, name:String, value:String):String {
		if (memoEntries >= MEMO_LIMIT) {
			resetMemo();
			// `table` was replaced by the reset; the next call stores the value.
			return value;
		}
		memoEntries++;
		table.set(name, value);
		return value;
	}

	/**
		Packages of private types that cannot be nested in their owner class,
		each with the Haxe-side name of the module that holds them instead:
		`pkg._Dog` with `DogPrivate`. Null, the usual case, when there are none.
		`RubyModuleNesting.reset` finds them and gives the reason.
	**/
	static var holders:Null<Map<String, String>> = null;

	public static function useHolders(found:Null<Map<String, String>>):Void {
		holders = found;
	}

	/** The holder of the private types in `pack`, or null when they nest in the owner as usual. **/
	public static inline function holderOf(pack:Array<String>):Null<String> {
		return holders == null ? null : holders.get(pack.join("."));
	}

	/** `pack` with the holder as its last part, when it has one. **/
	static function held(pack:Array<String>):Array<String> {
		var holder = holderOf(pack);
		return holder == null ? pack : pack.slice(0, pack.length - 1).concat([holder]);
	}

	public static function isKeyword(name:String):Bool {
		return RESERVED_KEYWORDS.indexOf(name) != -1;
	}

	public static function isReservedConstant(name:String):Bool {
		return RESERVED_CONSTANTS.indexOf(name) != -1;
	}

	public static function toLocalName(name:String):String {
		if (name == "this") {
			return "self";
		}
		if (name == null) {
			return escapeKeyword(lowerIdent(name, "hx_tmp"));
		}
		var known = localNames.get(name);
		return known != null ? known : remember(localNames, name, escapeKeyword(lowerIdent(name, "hx_tmp")));
	}

	public static function toMethodName(name:String):String {
		if (name == "new") {
			return "initialize";
		}
		if (name == null) {
			return escapeKeyword(lowerIdent(name, "hx_method"));
		}
		var known = methodNames.get(name);
		return known != null ? known : remember(methodNames, name, escapeKeyword(lowerIdent(name, "hx_method")));
	}

	/**
		`toMethodName` with the leading and trailing underscores of the Haxe name
		kept (`__fmt`, `_x`, `m_`). `RubyMemberNames` uses this spelling only when
		two members of one class would otherwise get one Ruby name.
	**/
	public static function toMethodNameKeepingEdgeUnderscores(name:String):String {
		var source = stripBackticks(name);
		var start = 0;
		while (start < source.length && source.charAt(start) == "_") {
			start++;
		}
		var end = source.length;
		while (end > start && source.charAt(end - 1) == "_") {
			end--;
		}
		return source.substring(0, start) + lowerIdent(source, "hx_method") + source.substring(end);
	}

	public static function toIvarName(name:String):String {
		var local = toLocalName(name);
		if (local == "self") {
			local = "self_";
		}
		return "@" + local;
	}

	public static function toConstantName(name:String):String {
		if (name == null) {
			return constantNameOf(name);
		}
		var known = constantNames.get(name);
		return known != null ? known : remember(constantNames, name, constantNameOf(name));
	}

	static function constantNameOf(name:String):String {
		var sanitized = sanitizeIdent(stripBackticks(name), "HxConst");
		var parts = sanitized.split("_");
		var out = new StringBuf();
		for (part in parts) {
			if (part == null || part.length == 0) {
				continue;
			}
			out.add(part.charAt(0).toUpperCase());
			if (part.length > 1) {
				out.add(part.substr(1));
			}
		}
		var constant = out.toString();
		if (constant == "") {
			constant = "HxConst";
		}
		if (isReservedConstant(constant)) {
			constant += "_";
		}
		return constant;
	}

	public static function modulePath(pack:Array<String>):Array<String> {
		return pack == null ? [] : [for (part in held(pack)) toConstantName(part)];
	}

	public static function fileStem(pack:Array<String>, typeName:String):String {
		var parts = pack == null ? [] : [for (part in pack) lowerIdent(part, "pkg")];
		parts.push(lowerIdent(typeName, "type"));
		return parts.join("_");
	}

	public static function fileName(typeName:String):String {
		return lowerIdent(typeName, "type");
	}

	public static function fileDir(pack:Array<String>):Null<String> {
		if (pack == null || pack.length == 0) {
			return null;
		}
		return [for (part in held(pack)) lowerIdent(part, "pkg")].join("/");
	}

	public static function escapeKeyword(name:String):String {
		return isKeyword(name) ? name + "_" : name;
	}

	public static function toSnakeCase(name:String):String {
		if (name == null || name == "") {
			return "";
		}
		var known = snakeNames.get(name);
		return known != null ? known : remember(snakeNames, name, snakeCaseOf(name));
	}

	/**
		Works on character codes: one `charAt` String for each character made
		this the most called allocation in the compiler. A character outside
		ASCII is never an upper-case boundary here, and it still goes through
		`String.toLowerCase` so that its spelling does not change.
	**/
	static function snakeCaseOf(name:String):String {
		var out = new StringBuf();
		var length = name.length;
		for (i in 0...length) {
			var code = StringTools.fastCodeAt(name, i);
			if (code >= 128) {
				out.add(name.charAt(i).toLowerCase());
				continue;
			}
			if (isUpperCode(code)) {
				if (i > 0) {
					var prev = StringTools.fastCodeAt(name, i - 1);
					var prevIsLowerOrDigit = isLowerCode(prev) || isDigitCode(prev);
					var nextIsLower = i + 1 < length && isLowerCode(StringTools.fastCodeAt(name, i + 1));
					if (prevIsLowerOrDigit || nextIsLower) {
						out.addChar("_".code);
					}
				}
				out.addChar(code + 32);
			} else {
				out.addChar(code);
			}
		}
		return out.toString();
	}

	static function lowerIdent(name:String, fallback:String):String {
		var snake = toSnakeCase(stripBackticks(name));
		var ident = sanitizeIdent(snake, fallback);
		if (startsWithDigit(ident)) {
			ident = "hx_" + ident;
		}
		return ident;
	}

	static function sanitizeIdent(name:String, fallback:String):String {
		if (name == null || name == "") {
			return fallback;
		}

		var out = new StringBuf();
		var prevUnderscore = false;
		for (i in 0...name.length) {
			var code = StringTools.fastCodeAt(name, i);
			if (code == "_".code || !isIdentCode(code)) {
				if (!prevUnderscore) {
					out.addChar("_".code);
				}
				prevUnderscore = true;
			} else {
				out.addChar(code);
				prevUnderscore = false;
			}
		}

		var ident = trimEdgeUnderscores(out.toString());
		return ident == "" ? fallback : ident;
	}

	static function stripBackticks(name:String):String {
		return name == null ? "" : name.split("`").join("");
	}

	static inline function isUpperCode(code:Int):Bool {
		return code >= "A".code && code <= "Z".code;
	}

	static inline function isLowerCode(code:Int):Bool {
		return code >= "a".code && code <= "z".code;
	}

	static inline function isDigitCode(code:Int):Bool {
		return code >= "0".code && code <= "9".code;
	}

	static inline function isIdentCode(code:Int):Bool {
		return isLowerCode(code) || isUpperCode(code) || isDigitCode(code) || code == "_".code;
	}

	static function startsWithDigit(value:String):Bool {
		return value != null && value.length > 0 && isDigitCode(StringTools.fastCodeAt(value, 0));
	}

	static function trimEdgeUnderscores(value:String):String {
		var start = 0;
		var end = value.length;
		while (start < end && StringTools.fastCodeAt(value, start) == "_".code) {
			start++;
		}
		while (end > start && StringTools.fastCodeAt(value, end - 1) == "_".code) {
			end--;
		}
		return value.substring(start, end);
	}
}
