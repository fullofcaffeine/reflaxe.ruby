/**
	Workloads for the runtime scaling contract (`npm run test:runtime-scaling`).

	Each case does `n` steps of one operation on a string of about `n`
	characters. `../scaling_check.rb` loads the compiled program, calls
	`Main.runCase` with a size and with ten times that size, and compares the
	cost of the two runs. Ten times the input must cost about ten times as much; the
	defects this guards against cost a hundred times as much. See `../README.md`.

	`runCase` returns a checksum so the check also proves that each loop did its
	work, and so the result of the loop is used.
**/
class Main {
	static function repeat(piece:String, times:Int):String {
		var parts:Array<String> = [];
		for (i in 0...times) {
			parts.push(piece);
		}
		return parts.join("");
	}

	static function charAtLoop(text:String):Int {
		var hits = 0;
		for (i in 0...text.length) {
			if (text.charAt(i) != "") {
				hits++;
			}
		}
		return hits;
	}

	static function charCodeAtLoop(text:String):Int {
		var hits = 0;
		for (i in 0...text.length) {
			if (text.charCodeAt(i) > 0) {
				hits++;
			}
		}
		return hits;
	}

	static function substrLoop(text:String):Int {
		var total = 0;
		for (i in 0...text.length) {
			total += text.substr(i, 1).length;
		}
		return total;
	}

	/**
		Reads by position without the `for (i in 0...text.length)` shape, so each
		read calls the runtime helper and does not become `each_char`.
	**/
	static function charCodeAtIndexed(text:String):Int {
		var hits = 0;
		var length = text.length;
		var position = 0;
		while (position < length) {
			if (text.charCodeAt(position) > 0) {
				hits++;
			}
			position += 1;
		}
		return hits;
	}

	/** A parser with its own position on long text: it reads the codes once, and then an Array by position. **/
	static function codesIndexed(text:String):Int {
		var codes = [for (i in 0...text.length) StringTools.fastCodeAt(text, i)];
		var hits = 0;
		var position = 0;
		while (position < codes.length) {
			if (codes[position] > 0) {
				hits++;
			}
			position += 1;
		}
		return hits;
	}

	static function stringBufAdd(n:Int):Int {
		var buffer = new StringBuf();
		for (i in 0...n) {
			buffer.add("x");
		}
		return buffer.toString().length;
	}

	static function stringBufAddChar(n:Int):Int {
		var buffer = new StringBuf();
		for (i in 0...n) {
			buffer.addChar(65 + (i % 26));
		}
		return buffer.toString().length;
	}

	static function stringBufAddSub(n:Int):Int {
		var buffer = new StringBuf();
		for (i in 0...n) {
			buffer.addSub("abcdef", i % 6, 1);
		}
		return buffer.toString().length;
	}

	static function eregSplit(text:String):Int {
		return (~/b/g.split(text).length - 1) * 2;
	}

	static function eregMap(text:String):Int {
		var calls = 0;
		~/b/g.map(text, function(match) {
			calls++;
			return match.matched(0);
		});
		return calls * 2;
	}

	/**
		Runs one case and returns its checksum, which equals `n` for every case.
		`n` must be even: the texts are `n / 2` copies of a two-character piece.
	**/
	public static function runCase(name:String, n:Int):Int {
		var ascii = repeat("ab", n >> 1);
		// Two-byte UTF-8 characters of the Basic Multilingual Plane.
		var wide = repeat("éя", n >> 1);
		return switch name {
			case "charAt ascii": charAtLoop(ascii);
			case "charCodeAt ascii": charCodeAtLoop(ascii);
			case "substr ascii": substrLoop(ascii);
			case "charAt wide": charAtLoop(wide);
			case "charCodeAt wide": charCodeAtLoop(wide);
			case "substr wide": substrLoop(wide);
			case "charCodeAt ascii indexed": charCodeAtIndexed(ascii);
			case "charCodeAt wide indexed": charCodeAtIndexed(wide);
			case "codes wide indexed": codesIndexed(wide);
			case "StringBuf.add": stringBufAdd(n);
			case "StringBuf.addChar": stringBufAddChar(n);
			case "StringBuf.addSub": stringBufAddSub(n);
			case "EReg.split": eregSplit(ascii);
			case "EReg.map": eregMap(ascii);
			case _: throw "unknown scaling case: " + name;
		}
	}

	/** The check calls `runCase` directly; running the program alone is a smoke run. **/
	static function main():Void {
		Sys.println("runtime-scaling fixture loaded " + runCase("charAt ascii", 2));
	}
}
