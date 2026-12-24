package rails.test;

import haxe.macro.Expr;
#if macro
import haxe.macro.Context;
import haxe.macro.Type;
import rails.macros.RailsDiagnosticCodes;
import reflaxe.macros.EditorRequest;
import reflaxe.macros.TypingWarnings;
import reflaxe.macros.UserCode;

using haxe.macro.TypeTools;
#end

/**
	The checked form of `Assert.includes` and `Assert.notIncludes`.

	The macros of `Assert` expand to `includes` and `notIncludes` of this class,
	and the compiler lowers those. Call the ones of `Assert`.

	The value gets the type of the elements, so `includes(roles, Admin)` needs no
	`Role.`. A value of another type is a mistake, but earlier releases accepted
	it. What the compiler says depends on what the test did:

	- `includes(titles, 5)` never passed when it ran, so it is an error.
	- `notIncludes(titles, 5)` always passes, and so tests nothing. It is a
	  warning.
	- `notIncludes(text, 5)` stops with an error in Ruby, which looks only for a
	  String in a String. It is a warning too, because it compiled.
	- `includes(roles, "admin")` can pass, because a `Role` can be a String in
	  Ruby. Nothing checks the text, so it is a warning.

	`-D reflaxe_ruby_strict_test_values` makes the warnings errors.
**/
class MembershipAssert {
	public static function includes<C, T>(collection:C, value:T):Void {
		throw "rails.test.MembershipAssert.includes must be lowered by reflaxe.ruby.";
	}

	public static function notIncludes<C, T>(collection:C, value:T):Void {
		throw "rails.test.MembershipAssert.notIncludes must be lowered by reflaxe.ruby.";
	}

	#if macro
	static inline final STRICT_DEFINE = "reflaxe_ruby_strict_test_values";

	/** The expansion of the four macros of `Assert`. **/
	public static function expand(collection:Expr, value:Null<Expr>, negative:Bool):Expr {
		var unfinished = EditorRequest.unfinishedCall(value, "value", [collection]);
		if (unfinished != null) {
			return unfinished;
		}
		return UserCode.expand(() -> {
			var collectionType = UserCode.typeof(collection);
			var element = elementType(collectionType);
			var checked = element == null ? value : elementValue(element, value, negative, isText(collectionType));
			return negative ? macro @:pos(Context.currentPos()) rails.test.MembershipAssert.notIncludes($collection,
				$checked) : macro @:pos(Context.currentPos())
				rails.test.MembershipAssert.includes($collection, $checked);
		});
	}

	/** `value`, typed as an element of the collection. Reports a type that no element has. `inText` is true when the collection is a String. **/
	static function elementValue(element:Type, value:Expr, negative:Bool, inText:Bool):Expr {
		var typed = {expr: ECheckType(value, element.toComplexType()), pos: value.pos};
		if (typeOrNull(typed) != null) {
			return typed;
		}
		var actual = typeOrNull(value);
		if (actual == null) {
			// The error of Haxe for the typed form names the element type.
			return typed;
		}
		// `actual` can be a parent of the element type, or a type that has no path.
		if (Context.unify(actual, element) || Context.unify(element, actual)) {
			return value;
		}
		var never = runtimeKind(element) != runtimeKind(actual) && runtimeKind(element) != Other && runtimeKind(actual) != Other;
		var text = '[${RailsDiagnosticCodes.TEST_MEMBER_TYPE}] The value has the type ${actual.toString()}, and the collection has ${element.toString()} values. ';
		if (never && !negative) {
			Context.error(text + "This check cannot pass.", value.pos);
		}
		text += never
			&& inText ? "Ruby raises a TypeError, because a String contains only a String." : never ? "This check always passes, so it tests nothing." : "Haxe cannot check that the two can be equal.";
		if (Context.defined(STRICT_DEFINE)) {
			Context.error(text, value.pos);
		}
		TypingWarnings.warn(text + " -D " + STRICT_DEFINE + " makes this warning an error.", value.pos);
		return value;
	}

	/** The type of the values that `collection` can have, or null when the compiler does not know it. A String has Strings in it. **/
	static function elementType(collection:Type):Null<Type> {
		var element = switch (collection.followWithAbstracts()) {
			case text = TInst(_.get() => {pack: [], name: "String"}, _): text;
			case TInst(_.get() => {pack: [], name: "Array"}, [element]): element;
			case TInst(_.get() => {pack: ["rails", "active_record"], name: "Relation"}, [model, _]): model;
			case _: null;
		}
		return element == null || element.follow().match(TMono(_) | TDynamic(_)) ? null : element;
	}

	static function isText(type:Type):Bool {
		return type.followWithAbstracts().match(TInst(_.get() => {pack: [], name: "String"}, _));
	}

	static function typeOrNull(expr:Expr):Null<Type> {
		return try UserCode.typeof(expr) catch (_:UserCodeError) null;
	}

	/**
		What a value certainly is in Ruby. An abstract of the app is `Other`: a
		Rails enum can be a number in Haxe and a String in Ruby. So is a type that
		allows null, because the collection can have a null too.
	**/
	static function runtimeKind(type:Type):RuntimeKind {
		return switch (type) {
			case TLazy(_) | TType(_, _): runtimeKind(type.follow(true));
			case TInst(_.get() => {pack: [], name: "String"}, _): Text;
			case TInst(_.get() => {pack: [], name: "Array"}, _): List;
			case TAbstract(_.get() => {pack: [], name: "Int" | "Float"}, _): Number;
			case TAbstract(_.get() => {pack: [], name: "Bool"}, _): Truth;
			case _: Other;
		}
	}
	#end
}

#if macro
private enum abstract RuntimeKind(Int) {
	var Other;
	var Text;
	var Number;
	var Truth;
	var List;
}
#end
