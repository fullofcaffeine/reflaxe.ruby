// The case from the exceptions area that does not match the interpreter today: a thrown anonymous
// structure caught as haxe.Exception. Its message is the text of the structure, and Ruby prints
// Hash inspect text there (see anon_to_string). The other cases of this area are in area_exc.
// From the 2026-11-29 compiler review.
import haxe.Exception;

class Main {
	static function main() {
		try {
			throw {a: 1};
		} catch (e:Exception) {
			Sys.println("Exception:" + e.message);
		}
	}
}
