/**
	Differential runtime contract: the Haxe interpreter is the oracle.

	`npm run test:runtime-parity` runs this program three times: with
	`haxe --interp`, and as Ruby compiled with the `ruby_first` and the
	`portable` profile. All three outputs must equal `../expected.stdout`.

	Every section below is one defect that this fixture keeps fixed. The cases
	only use behavior that the interpreter and the Ruby target agree on; see
	`../README.md` for the cases that are left out and why.

	Loop bounds come from run-time values (`count(...)`, array lengths). Haxe
	unrolls loops with constant bounds, which would hide loop defects.
**/
class Main {
	/** Returns `n` through a call so the compiler cannot treat it as a constant. **/
	static function count(n:Int):Int {
		return [for (i in 0...n) i].length;
	}

	static function repeat(piece:String, times:Int):String {
		var parts:Array<String> = [];
		for (i in 0...times) {
			parts.push(piece);
		}
		return parts.join("");
	}

	static function show(label:String, parts:Array<String>):Void {
		Sys.println(label + " " + parts.length + " <" + parts.join("|") + ">");
	}

	/**
		Character access. The runtime answers `charAt`, `charCodeAt` and `substr`
		by index instead of walking from the start of the string. The subjects are
		ASCII text and text of the Basic Multilingual Plane, short and longer than
		the 256-byte limit above which the runtime caches its scan of a string.
	**/
	static function characterAccess():Void {
		var subjects = [
			"",
			"abc",
			"héllo wörld",
			"яблоко",
			repeat("ab", count(200)),
			repeat("éя", count(200))
		];
		for (subject in subjects) {
			var codes = 0;
			var rebuilt = "";
			var pieces = 0;
			for (i in 0...subject.length) {
				codes += subject.charCodeAt(i);
				rebuilt += subject.charAt(i);
				pieces += subject.substr(i, 2).length;
			}
			Sys.println("chars " + subject.length + " " + codes + " " + (rebuilt == subject) + " " + pieces);
			Sys.println("edge <" + subject.charAt(-1) + "> <" + subject.charAt(subject.length) + "> " + subject.charCodeAt(-1) + " "
				+ subject.charCodeAt(subject.length));
		}
		for (subject in ["hello", "héllo wörld"]) {
			for (range in [
				[0, 2],
				[1, 100],
				[-3, 2],
				[-100, 2],
				[2, 0],
				[2, -1],
				[0, -100],
				[5, 1],
				[100, 1]
			]) {
				Sys.println("substr(" + range[0] + "," + range[1] + ") <" + subject.substr(range[0], range[1]) + ">");
			}
			Sys.println("substr(1) <" + subject.substr(1) + "> substr(-2) <" + subject.substr(-2) + ">");
			Sys.println("fast " + StringTools.fastCodeAt(subject, 1) + " " + StringTools.isSpace(subject + " ", subject.length));
		}
	}

	/**
		`StringBuf` is one mutable Ruby String. The result must still behave like
		an immutable Haxe String: a later append must not change an earlier
		`toString()` result.
	**/
	static function stringBuffer():Void {
		var empty = new StringBuf();
		Sys.println("empty " + empty.length + " <" + empty.toString() + ">");

		var buffer = new StringBuf();
		var missing:Null<String> = null;
		for (i in 0...count(3)) {
			buffer.add("s");
			buffer.add(i);
			buffer.add(true);
			buffer.add(missing);
			buffer.add([i, i + 1]);
			buffer.add(1.5);
			buffer.addChar(65 + i);
			buffer.addChar(233);
			buffer.addSub("héllo", 1, 2);
			buffer.addSub("héllo", 3);
			buffer.add("|");
		}
		var before = buffer.toString();
		Sys.println("buffer " + buffer.length + " " + (buffer.length == before.length) + " <" + before + ">");
		buffer.add("tail");
		Sys.println("after append " + before.length + " " + buffer.toString().length + " " + StringTools.endsWith(buffer.toString(), "tail"));
		Sys.println("interpolated <" + buffer + ">");
	}

	static function describeMatch(r:EReg):String {
		var pos = r.matchedPos();
		return "[" + r.matchedLeft() + "~" + r.matched(0) + "~" + r.matchedRight() + "@" + pos.pos + "+" + pos.len + "]";
	}

	/**
		`EReg.split` and `EReg.map`: with and without the `g` flag, matches that
		consume text on ASCII and non-ASCII subjects, and empty matches. Inside
		the `map` callback the match accessors describe the current match.
	**/
	static function regexSplitAndMap():Void {
		var ascii = ["", "a", "banana", "aaa", "xaax", "one, two,,three"];
		var wide = ["héllo wörld", "añana", "я, ты,,мы"];
		for (pattern in ["a", ",\\s*", "(a)(n)?", "l+", "[^a]"]) {
			for (subject in ascii.concat(wide)) {
				for (options in ["g", ""]) {
					var id = "/" + pattern + "/" + options + " <" + subject + ">";
					show("split " + id, new EReg(pattern, options).split(subject));
					Sys.println("map " + id + " <" + new EReg(pattern, options).map(subject, describeMatch) + ">");
				}
			}
		}
		// Empty matches: `map` agrees with the interpreter for every case.
		for (pattern in ["", "a*", "x*", "$", "^", "\\b", "(?=n)"]) {
			for (subject in ascii) {
				for (options in ["g", ""]) {
					Sys.println("map /"
						+ pattern
						+ "/"
						+ options
						+ " <"
						+ subject
						+ "> <"
						+ new EReg(pattern, options).map(subject, describeMatch)
						+ ">");
				}
			}
		}
		// Empty matches: `split` cases that are the same on every target.
		show("split /a*/g <banana>", ~/a*/g.split("banana"));
		show("split /x*/g <xaax>", ~/x*/g.split("xaax"));
		show("split /$/g <banana>", ~/$/g.split("banana"));
		show("split /^/g <banana>", ~/^/g.split("banana"));
		show("split //g <>", ~//g.split(""));
		show("split /x*/ <>", ~/x*/.split(""));

		var upper = ~/(n)/g;
		Sys.println("map state " + upper.map("banana", function(e) return e.matched(1).toUpperCase()));
	}

	/**
		`String.split` with a single space splits on each space and keeps empty
		fields. Ruby's `split(" ")` is a special whitespace mode that does neither.
	**/
	static function stringSplit():Void {
		show("space", "a b  c".split(" "));
		show("space edges", " a ".split(" "));
		show("space tab", "a\tb c".split(" "));
		show("two spaces", "a  b".split("  "));
		show("empty receiver", "".split(","));
		show("empty both", "".split(""));
		show("characters", "abc".split(""));
		show("trailing", "a,b,".split(","));
		show("only separator", ",".split(","));
	}

	/**
		`Math.pow` is Float arithmetic, trigonometry is not rounded to 0 or ±1,
		and `Std.int` of a non-finite value does not throw. Floats are compared,
		not printed, because float formatting is a separate contract.
	**/
	static function numbers():Void {
		var two = 2 + count(0);
		var minusOne = -1 - count(0);
		Sys.println("pow(2,-1)==0.5 " + (Math.pow(two, minusOne) == 0.5));
		Sys.println("pow(2,-1)*4 " + Std.int(Math.pow(two, minusOne) * 4));
		Sys.println("pow(0,-1) infinite " + (Math.pow(count(0), minusOne) == Math.POSITIVE_INFINITY));
		Sys.println("pow(2,10) " + Std.int(Math.pow(two, 10)));
		Sys.println("pow(10,400) infinite " + !Math.isFinite(Math.pow(10, 400 + count(0))));
		Sys.println("pow(-8,1/3) nan " + Math.isNaN(Math.pow(-8, 1 / (3 + count(0)))));
		var tiny = 1e-13 * (1 + count(0));
		Sys.println("sin(1e-13) nonzero " + (Math.sin(tiny) != 0));
		Sys.println("sin(1e-13) equals input " + (Math.sin(tiny) == tiny));
		Sys.println("cos(1e-7) below one " + (Math.cos(1e-7 * (1 + count(0))) < 1));
		Sys.println("sin(pi) nonzero " + (Math.sin(Math.PI * (1 + count(0))) != 0));
		Sys.println("int(-1.9) " + Std.int(-1.9 - count(0)));
		Sys.println("int(nan) " + Std.int(Math.NaN));
		Sys.println("int(-inf) " + Std.int(Math.NEGATIVE_INFINITY));
	}

	/**
		A `Sys` function used as a value must do the same as a direct call.
	**/
	static function sysFunctionValues():Void {
		Lambda.iter(["iter one", "iter two"], Sys.println);
		var print = Sys.print;
		print("printed ");
		print(12);
		print(null);
		Sys.println("");

		var clock = Sys.time;
		Sys.println("time value " + (clock() > 1000000000.0));
		var cpu = Sys.cpuTime;
		Sys.println("cpu time value " + (cpu() >= 0));

		var putEnv = Sys.putEnv;
		var getEnv = Sys.getEnv;
		putEnv("HXRUBY_RUNTIME_PARITY", "set");
		Sys.println("env " + getEnv("HXRUBY_RUNTIME_PARITY") + " " + Sys.getEnv("HXRUBY_RUNTIME_PARITY") + " " + Sys.environment()
			.get("HXRUBY_RUNTIME_PARITY"));
		Sys.println("env missing " + (getEnv("HXRUBY_RUNTIME_PARITY_MISSING") == null));

		var cwd = Sys.getCwd;
		Sys.println("cwd " + (cwd() == Sys.getCwd()) + " " + (cwd().length > 0));
		var args = Sys.args;
		Sys.println("args " + (args().length == Sys.args().length));

		var command = Sys.command;
		Sys.println("command " + command("exit 3") + " " + Sys.command("exit 0") + " " + command("sh", ["-c", "exit 4"]));

		var sleep = Sys.sleep;
		var started = Sys.time();
		sleep(0.05);
		Sys.println("sleep " + (Sys.time() - started >= 0.04));

		var exit = Sys.exit;
		exit(0);
		Sys.println("not reached: Sys.exit as a value must end the program");
	}

	static function main():Void {
		characterAccess();
		stringBuffer();
		regexSplitAndMap();
		stringSplit();
		numbers();
		sysFunctionValues();
	}
}
