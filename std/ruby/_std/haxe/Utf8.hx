package haxe;

/**
	Ruby implementation of the deprecated `haxe.Utf8` compatibility API.

	Why this override exists: the upstream fallback class throws
	`NotImplementedException` from `encode` and `decode`. A Haxe `String` on Ruby
	already holds Unicode characters, so the conversion between an ISO-8859-1
	string and a UTF-8 string changes no character: `encode` returns its input,
	and `decode` returns its input after it checks that every character fits
	ISO-8859-1. The other members are the upstream fallback bodies; positions
	and lengths are those of `String`.
**/
@:deprecated('haxe.Utf8 is deprecated. Use UnicodeString instead.')
class Utf8 {
	var __b:String;

	public function new(?size:Int) {
		__b = "";
	}

	public function addChar(c:Int):Void {
		__b += String.fromCharCode(c);
	}

	public function toString():String {
		return __b;
	}

	public static function iter(s:String, chars:Int->Void):Void {
		for (i in 0...s.length)
			chars(s.charCodeAt(i));
	}

	public static function encode(s:String):String {
		return s;
	}

	/** Throws when `s` holds a character that ISO-8859-1 cannot represent. **/
	public static function decode(s:String):String {
		for (i in 0...s.length) {
			if (s.charCodeAt(i) > 0xFF)
				throw "Utf8::decode invalid character";
		}
		return s;
	}

	public static function charCodeAt(s:String, index:Int):Int {
		return s.charCodeAt(index);
	}

	public static function validate(s:String):Bool {
		return true;
	}

	public static function length(s:String):Int {
		return s.length;
	}

	public static function compare(a:String, b:String):Int {
		return a > b ? 1 : (a == b ? 0 : -1);
	}

	public static function sub(s:String, pos:Int, len:Int):String {
		return s.substr(pos, len);
	}
}
