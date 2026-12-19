// The text of an Int (bead haxe_ruby-xq5l.19). Std.string, String +, and Sys.println use Ruby
// `to_s` for an Int that the compiler proves to hold an Integer, and HXRuby.stringify for every
// other Int; both profiles must print the text of the interpreter. Proven: literals, arithmetic
// on proven operands, haxe.Int32 results, .length, Std.int, Math.floor/ceil/round, loop counters,
// and locals whose every write is proven, closures included. Not proven: an Int that holds null
// (Null<Int>, an optional argument, an unset field, an array read past the end) or a Float (a
// Dynamic value). See docs/profiles.md "Text Of Values".
import haxe.Int32;

class Main {
	static var unset:Int;

	static function int(value:Int):Int
		return value;

	static function float(value:Float):Float
		return value;

	static function nothing():Null<Int>
		return null;

	static function optional(?value:Int):String
		return "optional=" + value + " " + Std.string(value);

	static function main() {
		literals();
		arithmetic();
		wrapped();
		lengthsAndCalls();
		loops();
		locals();
		unproven();
	}

	static function literals() {
		Sys.println(Std.string(42) + " " + Std.string(-5) + " " + Std.string(0x1F) + " " + ("zero=" + 0));
		Sys.println(7);
		Sys.print(-8);
		Sys.println("");
	}

	static function arithmetic() {
		var a = 9;
		var b = -4;
		Sys.println("sum=" + (a + b) + " diff=" + (b - a) + " product=" + (a * b) + " neg=" + (-a) + " not=" + (~b));
		Sys.println("mod=" + (a % 4) + " and=" + (a & 3) + " or=" + (b | 6) + " xor=" + (a ^ 5));
		var one = 1;
		Sys.println("shl=" + (a << 2) + " shl31=" + (one << 31) + " shl33=" + (a << 33) + " shr=" + (b >> 1) + " ushr=" + (a >>> 1));
		Sys.println("pick=" + (a > 5 ? a * 2 : b) + " " + Std.string(a < 5 ? a : b - 1));
		Sys.println(a + b);
	}

	static function wrapped() {
		var big:Int32 = 2147483647;
		var wrappedSum = big + 1;
		var wrappedProduct = big * 2;
		Sys.println("int32 " + wrappedSum + " " + Std.string(wrappedProduct) + " " + (wrappedSum - 1));
	}

	static function lengthsAndCalls() {
		var text = "héllo";
		var items = [1, 2];
		Sys.println("length " + text.length + " " + Std.string(items.length) + " " + "".length);
		Sys.println("int " + Std.int(float(2.7)) + " " + Std.int(float(-2.7)) + " " + Std.string(Std.int(float(1e9))));
		Sys.println("math "
			+ Math.floor(float(-2.5))
			+ " "
			+ Math.ceil(float(-2.5))
			+ " "
			+ Math.round(float(-2.5))
			+ " "
			+ Math.round(float(2.5)));
		// Core extern methods declared to return Int.
		Sys.println("extern "
			+ text.indexOf("l")
			+ " "
			+ text.indexOf("z")
			+ " "
			+ items.push(3)
			+ " "
			+ items.indexOf(2)
			+ " "
			+ items.lastIndexOf(9));
	}

	static function loops() {
		var three = int(3);
		var minus = int(-7);
		var pairs = "";
		for (i in 0...three) {
			for (j in i...three) {
				pairs += "(" + i + "," + j + ")";
			}
		}
		Sys.println(pairs);
		var sum = 0;
		var last = -1;
		for (i in 0...three) {
			sum += i * i;
			last = i;
		}
		Sys.println("sum=" + sum + " last=" + last);
		var negative = "";
		for (k in minus...minus + 2) {
			negative += Std.string(k) + " ";
		}
		Sys.println(negative);
		var passes = 0;
		do {
			passes++;
		} while (passes < three);
		Sys.println("passes=" + passes);
	}

	static function locals() {
		var x = 5;
		x *= 3;
		x -= 1;
		x <<= 1;
		x %= 9;
		x++;
		x--;
		Sys.println("x=" + x);
		var counter = 0;
		var bump = () -> counter += 2;
		bump();
		bump();
		Sys.println("counter=" + counter + " post=" + Std.string(counter++) + " pre=" + Std.string(++counter) + " now=" + counter);
	}

	static function unproven() {
		var maybe:Null<Int> = nothing();
		var held:Int = maybe;
		Sys.println("held=" + held + " " + Std.string(held));
		var reassigned = 1;
		reassigned = nothing();
		Sys.println("reassigned=" + reassigned);
		var viaClosure = 2;
		var set = (value:Null<Int>) -> viaClosure = value;
		set(null);
		Sys.println("viaClosure=" + viaClosure);
		var loose:Dynamic = float(2.0);
		var fromDynamic:Int = loose;
		Sys.println("dynamic=" + fromDynamic + " " + Std.string(fromDynamic) + " " + (fromDynamic + 1));
		Sys.println(optional());
		Sys.println(optional(5));
		Sys.println("unset=" + unset + " " + Std.string(unset));
		var items = [1, 2];
		Sys.println("past end=" + items[5]);
		var chosen = switch (int(3)) {
			case 3: 30;
			default: 0;
		}
		Sys.println("chosen=" + chosen + " field=" + {count: 2}.count);
	}
}
