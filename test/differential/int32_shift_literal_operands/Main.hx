// Checks Int shifts with one literal operand. The compiler masks a literal shift count to five
// bits at compile time and drops the `to_i` and the clamp of a literal shifted value; the clamp
// of a left-shift result stays. The values sit at the edges of the signed 32-bit range.
// `>>>` by a count of zero is left out: its unsigned result is an intentional difference
// (int_overflow_wrap). For bead haxe_ruby-d4ue.4.
class Main {
	static function values():Array<Int> {
		return [
			0,
			1,
			-1,
			5,
			-8,
			0x3FFFFFFF,
			0x40000000,
			-0x40000000,
			-0x40000001,
			2147483647,
			-2147483648
		];
	}

	static function counts():Array<Int> {
		return [1, 2, 30, 31, 33, -1, -31];
	}

	static function main() {
		for (v in values()) {
			Sys.println(v + " << " + [v << 0, v << 1, v << 2, v << 31, v << 32, v << 33, v << -1].join(","));
			Sys.println(v + " >> " + [v >> 0, v >> 1, v >> 31, v >> 32, v >> 33, v >> -1].join(","));
			Sys.println(v + " >>> " + [v >>> 1, v >>> 31, v >>> 33, v >>> -1].join(","));
		}
		for (n in counts()) {
			Sys.println("1 << " + n + " = " + (1 << n) + ", -1 << " + n + " = " + (-1 << n) + ", 3 << " + n + " = " + (3 << n));
			Sys.println("1 >> " + n + " = " + (1 >> n) + ", -1 >> " + n + " = " + (-1 >> n) + ", -8 >> " + n + " = " + (-8 >> n));
			Sys.println("-1 >>> " + n + " = " + (-1 >>> n) + ", 8 >>> " + n + " = " + (8 >>> n));
		}
	}
}
