// Checks break and continue inside a switch inside a for loop over an array, with a default
// case that has a body. The compiler refuses this program today. From the 2026-11-29 compiler review.
class Main {
	static function main() {
		var out = [];
		for (k in [1, 2, 3, 4]) {
			switch (k) {
				case 3:
					break;
				case 2:
					continue;
				default:
					out.push(k);
			}
			out.push(-1);
		}
		Sys.println(out);
	}
}
