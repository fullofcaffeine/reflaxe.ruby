// Checks break and continue inside a switch inside a while loop. The compiler refuses this
// program today. From the 2026-11-29 compiler review.
class Main {
	static function f(n:Int):String {
		var i = 0;
		while (i < n) {
			i++;
			switch (i) {
				case 2:
					break;
				case 1:
					continue;
				default:
			}
		}
		return "end";
	}

	static function main() {
		Sys.println(f(3) + f(2) + f(1) + f(8));
	}
}
