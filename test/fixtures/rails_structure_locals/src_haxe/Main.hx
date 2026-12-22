import support.TripSources;

// Structure-typed template locals (haxe_ruby-5ef1.55). A structure type takes
// an object or a Haxe object literal, and an object literal is a Ruby Hash.
// `scripts/ci/component-smoke.js` compiles this program alone, and with
// `../literal`, whose renders pass object literals. The snapshot cases
// `rails_structure_locals` and `rails_structure_locals_string_keys` show the ERB.
class Main {
	static function main():Void {
		TripSources.trip();
		TripSources.traveler();
	}
}
