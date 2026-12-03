// A case from the exceptions area: a thrown anonymous structure caught as haxe.Exception. Its
// message is the Haxe text of the structure (see anon_to_string and docs/profiles.md, "Text Of
// Values"). The other cases of this area are in area_exc.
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
