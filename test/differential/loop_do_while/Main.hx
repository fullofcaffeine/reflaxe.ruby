// Checks do-while: the body runs one time before the first test, and continue and break work
// inside the body. From the 2026-11-29 compiler review.
class Main {
	static function main() {
		var i = 10;
		var n = 0;
		do {
			i++;
			n++;
		} while (i < 5);
		Sys.println(i + " " + n);
		var s = "";
		var q:Array<Int> = [];
		do {
			s += "body";
		} while (q.length > 0);
		Sys.println(s);
		var k = 0;
		do {
			k++;
			if (k == 2)
				continue;
			if (k > 3)
				break;
		} while (k < 10);
		Sys.println(k);
		var c = 0;
		var t = 0;
		do {
			t++;
			continue;
		} while (c++ < 2);
		Sys.println(t + " " + c);
	}
}
