package rails.test;

import haxe.macro.Expr;
import rails.action_controller.Status;

/** The conditions of `assertSelect`. Without one, the page must have at least one match. **/
typedef SelectOptions = {
	/** The text of each match, without the tags in it. **/
	@:optional var text:String;

	/** The inner HTML of each match. **/
	@:optional var html:String;

	/** The number of matches. `0` checks that there is none. **/
	@:optional var count:Int;

	@:optional var minimum:Int;
	@:optional var maximum:Int;
}

/**
	Typed RailsHx assertion facade.

	These helpers exist for Haxe authoring ergonomics and IntelliSense. The Ruby
	compiler recognizes calls to this class inside `@:railsTest` sources and
	lowers them directly to ordinary helpers for the selected adapter, such as
	Minitest `assert_equal` or RSpec `expect(...).to eq(...)`. The fallback
	bodies fail loudly if a helper escapes compiler lowering.
**/
class Assert {
	public static function equal<T>(expected:T, actual:T):Void {
		unlowered("equal");
	}

	public static function assertEqual<T>(expected:T, actual:T):Void {
		unlowered("assertEqual");
	}

	public static function notEqual<T>(expected:T, actual:T):Void {
		unlowered("notEqual");
	}

	public static function assertNotEqual<T>(expected:T, actual:T):Void {
		unlowered("assertNotEqual");
	}

	public static function truthy(condition:Bool):Void {
		unlowered("truthy");
	}

	public static function assertTrue(condition:Bool):Void {
		unlowered("assertTrue");
	}

	public static function falsy(condition:Bool):Void {
		unlowered("falsy");
	}

	public static function assertFalse(condition:Bool):Void {
		unlowered("assertFalse");
	}

	/**
		Checks that a list, a relation or a text contains `value`:
		`includes(responseBody(), "Saved")`. The value has the type of the elements,
		so `includes(roles, Admin)` works. See `MembershipAssert` for the message
		about a value of another type.
	**/
	public static macro function includes(collection:Expr, ?value:Expr):Expr {
		return MembershipAssert.expand(collection, value, false);
	}

	public static macro function assertIncludes(collection:Expr, ?value:Expr):Expr {
		return MembershipAssert.expand(collection, value, false);
	}

	/** Checks that a list, a relation or a text does not contain `value`. **/
	public static macro function notIncludes(collection:Expr, ?value:Expr):Expr {
		return MembershipAssert.expand(collection, value, true);
	}

	public static macro function assertNotIncludes(collection:Expr, ?value:Expr):Expr {
		return MembershipAssert.expand(collection, value, true);
	}

	public static function nilValue<T>(value:Null<T>):Void {
		unlowered("nilValue");
	}

	public static function assertNil<T>(value:Null<T>):Void {
		unlowered("assertNil");
	}

	public static function notNil<T>(value:Null<T>):Void {
		unlowered("notNil");
	}

	public static function assertNotNil<T>(value:Null<T>):Void {
		unlowered("assertNotNil");
	}

	public static function assertResponse(status:Status):Void {
		unlowered("assertResponse");
	}

	public static function assertRedirectedTo(path:String):Void {
		unlowered("assertRedirectedTo");
	}

	public static function assertDifference<T>(measure:Void->T, difference:Int, body:Void->Void):Void {
		unlowered("assertDifference");
	}

	public static function assertNoDifference<T>(measure:Void->T, body:Void->Void):Void {
		unlowered("assertNoDifference");
	}

	/**
		Checks the elements of the response page that match a CSS selector:
		`assertSelect("h1", {text: "Todos"})`. An attribute or an HTML entity does
		not have to be spelled as in the page source.
	**/
	public static function assertSelect(selector:String, ?options:SelectOptions):Void {
		unlowered("assertSelect");
	}

	/**
		Checks that `body` raises `exception`: `assertRaises(RecordNotFound, () -> Todo.find(0))`.
		RSpec also accepts a subclass. Minitest does too.
	**/
	public static function assertRaises<T>(exception:Class<T>, body:Void->Void):Void {
		unlowered("assertRaises");
	}

	static function unlowered(name:String):Void {
		throw 'rails.test.Assert.$name must be lowered by reflaxe.ruby.';
	}
}
