// Compile-time regression fixture: a long chain of String method calls.
//
// Demonstrates: forty chained calls on one `String` receiver, mixing the
// methods that the compiler lowers natively (`toUpperCase`, `toLowerCase`)
// with the ones it routes through `HXRuby` runtime helpers (`substr`,
// `substring`).
// Type safety: every link is an ordinary Haxe `String` method, so a wrong
// argument type or a call on a non-String result fails in Haxe before any Ruby
// is emitted. No `Dynamic`, `cast`, or reflection is involved.
// IntelliSense: editors should offer the normal `String` members after each
// link, because each call returns `String`.
// Ruby output: one nested expression in `main.rb` in which each receiver
// appears exactly once.
//
// Why this exists: the String-call lowering once lowered its receiver three
// times per link and discarded two of the results. Compile time then grew as
// 3^n with the chain length: a 16-link chain already took several times as
// long as an empty program, and this file did not finish. The snapshot lane
// compiles it, so a return of that behavior shows up as a CI timeout instead
// of a slow build in a user project.
class Main {
	static function main():Void {
		Sys.println(chained("Typed Ruby, written in Haxe"));
		Sys.println(chained("A second, longer receiver that the 48 and 64 character limits shorten"));
	}

	// The chain lives in its own function so that the receiver is a parameter.
	// Haxe therefore cannot fold any link into a constant before the Ruby
	// compiler sees the expression.
	static function chained(value:String):String {
		return value.toUpperCase()
			.substr(1)
			.toLowerCase()
			.substring(0, 64)
			.substr(0, 48)
			.toUpperCase()
			.substr(1)
			.toLowerCase()
			.substring(0, 64)
			.substr(0, 48)
			.toUpperCase()
			.substr(1)
			.toLowerCase()
			.substring(0, 64)
			.substr(0, 48)
			.toUpperCase()
			.substr(1)
			.toLowerCase()
			.substring(0, 64)
			.substr(0, 48)
			.toUpperCase()
			.substr(1)
			.toLowerCase()
			.substring(0, 64)
			.substr(0, 48)
			.toUpperCase()
			.substr(1)
			.toLowerCase()
			.substring(0, 64)
			.substr(0, 48)
			.toUpperCase()
			.substr(1)
			.toLowerCase()
			.substring(0, 64)
			.substr(0, 48)
			.toUpperCase()
			.substr(1)
			.toLowerCase()
			.substring(0, 64)
			.substr(0, 48);
	}
}
