// Fixture for one editing session in the warm compile-server parity gate
// (`npm run test:warm-server-parity`).
//
// The gate makes and corrects errors, changes defines and sends completion
// requests between compiles. The output is different in each profile, with
// `reflaxe_ruby_string_key_structures`, and in Rails mode.
import Shapes.Outline;

class Main {
	static function main():Void {
		var shape:Shapes = new NamedShape(2, 3);
		var draft:Draft = {title: "a", count: 2};
		Sys.println(shape.area() % -4);
		Sys.println(shape.scaled({by: 2}));
		Sys.println(describe(draft));
		Sys.println(Std.string(Square(3)));
	}

	static function describe(draft:Draft):String {
		draft.count = draft.count + 1;
		return draft.title + draft.count;
	}
}

typedef Draft = {
	var title:String;
	var count:Int;
}
