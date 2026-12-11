// Checks every `for (i in 0...text.length)` loop that the compiler lowers to `text.each_char`, and
// the nearby shapes that must keep the `while` form. Each case reads the text one character at a
// time, on ASCII text, two-byte characters, a character outside the Basic Multilingual Plane, a
// combining mark, and empty text (docs/string-index-units.md). For bead haxe_ruby-d4ue.3.
class Main {
	static final TEXTS = ["abc", "héllo", "a😀b😀", "éx", "", "😀"];

	static function s(x:String):String
		return x;

	// Every kind of character read, the index alone, and a read at another position.
	static function reads(text:String):String {
		var out = [];
		for (i in 0...text.length) {
			out.push(text.charAt(i) + ":" + text.charCodeAt(i) + ":" + StringTools.fastCodeAt(text, i) + ":" + StringTools.unsafeCodeAt(text, i) + ":"
				+ text.substr(i, 1) + "@" + i + "/" + text.charCodeAt(i + 1) + "/[" + text.charAt(i + 1) + "]");
		}
		return out.join(" ");
	}

	// Only character codes, and the index is not read: `each_char` without `with_index`.
	static function codes(text:String):Int {
		var total = 0;
		for (i in 0...text.length) {
			total = total * 31 + text.charCodeAt(i);
			total = total % 1000003;
		}
		return total;
	}

	// The first statement names the character: the block parameter takes its name.
	static function named(text:String):String {
		var out = "";
		for (i in 0...text.length) {
			var c = text.charAt(i);
			out += c == "😀" ? "<E>" : c.toUpperCase();
			out += text.charAt(i) == c ? "" : "!";
		}
		return out;
	}

	// The named character is assigned later, so other reads must not use it.
	static function namedReassigned(text:String):String {
		var out = "";
		for (i in 0...text.length) {
			var c = text.charAt(i);
			c = c + "+";
			out += c + text.charAt(i);
		}
		return out;
	}

	// The text is assigned in the loop: the length stays the first one, and reads see the new text.
	static function textReassigned(text:String):String {
		var out = [];
		for (i in 0...text.length) {
			out.push(text.charAt(i));
			if (i == 0) {
				text = "Zy😀wvutsr";
			}
		}
		return out.join(",");
	}

	// A closure captures the text and assigns it.
	static function textCaptured(text:String):String {
		var out = [];
		var change = () -> text = "QRSTUVWXYZ";
		for (i in 0...text.length) {
			out.push(text.charAt(i));
			change();
		}
		return out.join(",");
	}

	// Closures made in the body keep their own pass: the character and the index. The first loop
	// keeps the `while` form, because its closure captures the text.
	static function closures(text:String):String {
		var fs:Array<Void->String> = [];
		for (i in 0...text.length) {
			var code = text.charCodeAt(i);
			fs.push(() -> text.charAt(i) + i + "#" + code);
		}
		return [for (f in fs) f()].join(",") + " " + passClosures(text);
	}

	static function passClosures(text:String):String {
		var fs:Array<Void->String> = [];
		for (i in 0...text.length) {
			var c = text.charAt(i);
			var code = text.charCodeAt(i);
			fs.push(() -> c + i + "#" + code);
		}
		return [for (f in fs) f()].join(",");
	}

	static function breakContinue(text:String):String {
		var out = [];
		for (i in 0...text.length) {
			if (text.charAt(i) == "b") {
				continue;
			}
			if (text.charCodeAt(i) > 0xFFFF && i > 2) {
				break;
			}
			out.push(text.charAt(i));
		}
		return out.join("");
	}

	// `return` inside the loop leaves the function, and inside a closure only the closure.
	static function firstWide(text:String):Int {
		for (i in 0...text.length) {
			if (text.charCodeAt(i) > 127) {
				return i;
			}
		}
		return -1;
	}

	static function closureReturn(text:String):String {
		var find = function(code:Int):Int {
			for (i in 0...text.length) {
				if (StringTools.fastCodeAt(text, i) == code) {
					return i;
				}
			}
			return -1;
		};
		return find("b".code) + "," + find(0x1F600) + "," + find(1);
	}

	// Nested loops over the same text, two loops in a row, and a local named `char`.
	static function nested(text:String):String {
		var char = "*";
		var pairs = 0;
		for (i in 0...text.length) {
			for (j in 0...text.length) {
				if (text.charAt(i) == text.charAt(j) && i != j) {
					pairs++;
				}
			}
		}
		var again = "";
		for (i in 0...text.length) {
			again += text.charAt(i) + char;
		}
		return pairs + " " + again;
	}

	// A loop that does not read the text keeps the `while` form, and so does a loop that starts at 1.
	static function untouched(text:String):String {
		var count = 0;
		for (i in 0...text.length) {
			count += i;
		}
		var tail = "";
		for (i in 1...text.length) {
			tail += text.charAt(i);
		}
		return count + " " + tail;
	}

	// A `switch` with `break` in the body: Haxe marks the loop with `@:loopLabel`.
	static function switchBreak(text:String):String {
		var out = "";
		for (i in 0...text.length) {
			switch (text.charAt(i)) {
				case "l":
					break;
				case "é":
					out += "E";
				case other:
					out += other;
			}
		}
		return out;
	}

	// A `switch` on the code with `continue`, as in a tokenizer.
	static function switchContinue(text:String):String {
		var out = [];
		for (i in 0...text.length) {
			switch (text.charCodeAt(i)) {
				case "a".code | "l".code:
					continue;
				case code if (code > 0xFFFF):
					out.push("wide@" + i);
				case code:
					out.push(String.fromCharCode(code));
			}
		}
		return out.join("");
	}

	// Text built with StringBuf, read in a loop.
	static function built():String {
		var buffer = new StringBuf();
		buffer.add("x");
		buffer.addChar(0x1F600);
		buffer.addSub("héllo", 1, 2);
		buffer.addChar("y".code);
		var text = buffer.toString();
		var out = [];
		for (i in 0...text.length) {
			out.push(text.charCodeAt(i));
		}
		return text.length + " " + out.join(",");
	}

	static function main() {
		for (text in TEXTS) {
			var t = s(text);
			Sys.println("[" + t + "] length " + t.length);
			Sys.println("  reads " + reads(t));
			Sys.println("  codes " + codes(t));
			Sys.println("  named " + named(t) + " / " + namedReassigned(t));
			Sys.println("  textReassigned " + textReassigned(t));
			Sys.println("  textCaptured " + textCaptured(t));
			Sys.println("  closures " + closures(t));
			Sys.println("  breakContinue " + breakContinue(t));
			Sys.println("  firstWide " + firstWide(t) + " closureReturn " + closureReturn(t));
			Sys.println("  nested " + nested(t));
			Sys.println("  untouched " + untouched(t));
			Sys.println("  switchBreak " + switchBreak(t) + " switchContinue " + switchContinue(t));
		}
		Sys.println("built " + built());
		Sys.println("long codes " + codes(StringTools.lpad("", "é😀a", 3000)));
	}
}
