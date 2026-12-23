import loose.Loose;
import loose.LooseBase;

// `scripts/ci/strict-types-smoke.js` compiles this file with
// `-D reflaxe_ruby_strict_types`, for Ruby and for JavaScript. Each line that
// ends with an `error:` comment must have exactly one error with that text, and
// no other line may have one. The word cast, untyped or Dynamic in a comment or
// a string, as in this one, is no code. Positions count characters: é 👽.
typedef Row = {
	var name:String;
	var ?extra:Dynamic; // error: extra has the type Null<Dynamic>
}

typedef Loosely = Dynamic; // error: Loosely has the type Dynamic

typedef Known = {
	var name:String;
}

enum Message {
	Text(value:String);
	Raw(value:Dynamic); // error: value : Dynamic
}

abstract Handle(Dynamic) { // error: Handle has the type Dynamic
	public inline function new(value:String) {
		this = value;
	}
}

@:rubyAllowUntyped("The gem returns this handle, and only label reads it.")
abstract Wrapped(Dynamic) {
	public inline function new() {
		this = Loose.row();
	}

	public function label():String {
		return this.name;
	}
}

class Receiver extends LooseBase {
	// The library chose this type, so only the use of the value is reported.
	override public function receive(payload:Dynamic):Dynamic {
		Loose.show(payload);
		return payload.name; // error: does not know the field name
	}
}

class Box<T> {
	public final value:T;

	public function new(value:T) {
		this.value = value;
	}
}

class DynamicBox extends Box<Dynamic> {} // error: DynamicBox gives Box the type parameter Dynamic

class Main {
	static var cache:Map<String, Any> = []; // error: cache has the type Map<String, Any>
	static var total:Int = 0;

	static function describe(count:Int, value:Dynamic):String { // error: value has the type Dynamic
		return count + value.name;
	}

	static function load():Array<Dynamic> { // error: load returns Array<Dynamic>
		return [];
	}

	static function values():Void {
		var row = Loose.row(); // error: This value has the type Dynamic
		var name:String = Loose.row().name; // error: This value has the type Dynamic
		var rows = Loose.rows(); // error: This value has the type Array<Dynamic>
		var first:Known = Loose.rows()[0]; // error: This value has the type Dynamic
		var parsed:Known = haxe.Json.parse('{"name": "Ada"}'); // error: This value has the type Dynamic
		var inlined = Loose.inlineRow(); // error: This value has the type Dynamic
		var up = ({name: "Ada"} : Dynamic); // error: gives a typed value the type Dynamic
		trace(row.name, name, rows[0].name, first, parsed, inlined, up);
	}

	static function escapes(known:Known):Void {
		var text:String = cast known; // error: This cast is not checked
		var nested = 'é ${(cast text : Int)}'; // error: This cast is not checked
		var hidden:Int = untyped known.age; // error: untyped stops the type check
		Reflect.setField(known, "name", nested); // error: Reflect uses a field by its name
		var read:String = Reflect.field(known, "name"); // error: Reflect uses a field by its name
		var anything:Any = hidden; // error: anything has the type Any
		var back:Int = anything;
		try {
			total += back;
		} catch (error:Dynamic) { // error: error has the type Dynamic. Catch haxe.Exception
			trace(read);
		}
		Loose.each(row -> trace(row.name)); // error: The library gives row a value of the type Dynamic
		Loose.each((row:Known) -> trace(row.name)); // error: The library gives row a value of the type Dynamic
		Loose.each((row:Dynamic) -> trace(row.name)); // error: row has the type Dynamic
	}

	static function generated(known:Known):String {
		// The macro writes `untyped` before the one below.
		var seen = Loose.generated(known);
		return seen + untyped known.age; // error: untyped stops the type check
	}

	/** None of this leaves the type system. **/
	static function safe(known:Known):Void {
		var castle = known; // not a cast, not untyped
		Loose.row();
		Loose.show(known);
		Loose.show(castle.name + "untyped " + 'cast Dynamic');
		Loose.inlineName(known);
		Loose.inlineHas(known, "name");
		Loose.generated(known);
		trace(~/untyped/.match(castle.name), Reflect.compare(1, 2), Std.isOfType(known, String));
		var checked = Std.downcast(new LooseBase(), Receiver);
		var checkedCast = cast(new Receiver(), LooseBase);
		var scores:haxe.DynamicAccess<Int> = {ada: 1};
		scores["bob"] = 2;
		for (name => score in scores) {
			trace(name, score, checked == null, checkedCast == null);
		}
		try {
			total++;
		} catch (error) {
			trace(error.message);
		}
	}

	@:rubyAllowUntyped("The example shows a method that is allowed as a whole.")
	static function allowedMethod(value:Dynamic):Dynamic {
		return untyped value.name;
	}

	static function allowedPlaces(known:Known):Void {
		var one:Int = @:rubyAllowUntyped("The \"age\" column is an integer.") cast known;
		@:rubyAllowUntyped('The row has two known columns.') var row:Dynamic = Loose.row();
		var age:Int = @:rubyAllowUntyped("Set by a plugin.") untyped known.age;
		trace(one, row.name, age, @:rubyAllowUntyped("Only printed.") Loose.row().name);
		var same = @:rubyAllowUntyped("Only the left side is allowed.") Loose.row() == Loose.row(); // error: This value has the type Dynamic
		var noReason:Int = @:rubyAllowUntyped cast known; // error: This cast is not checked // error: needs a reason
		var emptyReason:Int = @:rubyAllowUntyped("  ") cast known; // error: This cast is not checked // error: needs a reason
		trace(same, noReason, emptyReason);
	}

	static function main():Void {
		values();
		escapes({name: "Ada"});
		generated({name: "Ada"});
		safe({name: "Ada"});
		allowedMethod(1);
		new DynamicBox(1);
		load();
		allowedPlaces({name: "Ada"});
		trace(new Wrapped().label(), new Handle("a") == null, describe(1, 2), cache, Text("a"),
			new Receiver().receive(1)); // error: This value has the type Dynamic
	}
}
