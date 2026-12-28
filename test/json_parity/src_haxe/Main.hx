/**
	Broader-suite haxe.Json parity runner for Ruby.

	The scalar/object/parser cases are adapted from upstream
	`tests/unit/src/unit/TestJson.hx`; invalid input comes from Issue4592, class
	pretty-printing from Issue11560, and replacer traversal from the documented
	`haxe.Json.stringify`/`haxe.format.JsonPrinter` contract.
**/
class Main {
	static function main():Void {
		var encoded = haxe.Json.stringify({x: -4500, y: 1.456, a: ["hello", "wor'\"\n\t\rd"]});
		var body = encoded.substr(1, encoded.length - 2);
		var parts = body.split(",");
		JsonParityAssert.isTrue(parts.remove('"x":-4500'), "integer field");
		JsonParityAssert.isTrue(parts.remove('"y":1.456'), "float field");
		JsonParityAssert.isTrue(parts.remove('"a":["hello"'), "array field");
		JsonParityAssert.isTrue(parts.remove('"wor\'\\"\\n\\t\\rd"]'), "escaped string field");
		JsonParityAssert.equal("", parts.join("#"), "object fragments");

		var scalars:Array<Dynamic> = [
			true,
			false,
			null,
			0,
			145,
			-145,
			0.15461,
			-485.15461,
			1e10,
			-1e-10,
			"",
			"hello",
			"he\n\r\t\\\\llo"
		];
		for (value in scalars) {
			JsonParityAssert.equal(value, haxe.Json.parse(haxe.Json.stringify(value)), "scalar round trip");
		}

		assertStableRoundTrip({field: 4});
		assertStableRoundTrip({test: {nested: null}});
		var mixed:Array<Dynamic> = [1, 2, 3, "str"];
		assertStableRoundTrip({array: mixed});

		// Haxe's parser (and JavaScript's) keeps the last value of a duplicated key.
		// The json gem rejects duplicates by default from json 3.0.
		var duplicated:Dynamic = haxe.Json.parse('{"a":1,"a":2,"nested":{"b":3,"b":4}}');
		JsonParityAssert.equal(2, Reflect.field(duplicated, "a"), "duplicated key keeps the last value");
		JsonParityAssert.equal(4, Reflect.field(Reflect.field(duplicated, "nested"), "b"), "nested duplicated key");
		JsonParityAssert.equal(2, Reflect.fields(duplicated).length, "duplicated key is one field");

		JsonParityAssert.equal("é", haxe.Json.parse('"\\u00E9"'), "unicode escape");
		JsonParityAssert.equal("👽", haxe.Json.parse('"\\ud83d\\udc7d"'), "surrogate pair");
		// The escaped backslash makes the first six characters literal text.
		// Ruby strings need a valid replacement for the remaining low surrogate.
		JsonParityAssert.equal("\\ud83d\u{FFFD}", haxe.Json.parse('"\\\\ud83d\\ude00"'), "literal text before a lone low surrogate");
		JsonParityAssert.equal("null", haxe.Json.stringify(Math.POSITIVE_INFINITY), "positive infinity");
		JsonParityAssert.equal("null", haxe.Json.stringify(Math.NEGATIVE_INFINITY), "negative infinity");
		JsonParityAssert.equal("null", haxe.Json.stringify(Math.NaN), "NaN");
		JsonParityAssert.equal('"<fun>"', haxe.Json.stringify(function() {}), "root function");
		JsonParityAssert.equal('{"value":1}', haxe.Json.stringify({callback: function() {}, value: 1}), "object function field");
		JsonParityAssert.equal("1", haxe.Json.stringify(JsonParityChoice.Second), "enum index");
		JsonParityAssert.equal('{"one":{"two":"three"}}', haxe.Json.stringify({one: {two: "three"}}), "nested object");

		var replacerKeys:Array<String> = [];
		var replaced:Dynamic = haxe.Json.parse(haxe.Json.stringify({count: 2, values: [3]}, function(key:Dynamic, value:Dynamic):Dynamic {
			replacerKeys.push(Std.string(key));
			return Std.isOfType(value, Int) ? value * 2 : value;
		}));
		JsonParityAssert.equal(4, Reflect.field(replaced, "count"), "replacer object field");
		JsonParityAssert.equal(6, Reflect.field(replaced, "values")[0], "replacer array field");
		JsonParityAssert.isTrue(replacerKeys.indexOf("") >= 0, "replacer root key");
		JsonParityAssert.isTrue(replacerKeys.indexOf("count") >= 0, "replacer object key");
		JsonParityAssert.isTrue(replacerKeys.indexOf("0") >= 0, "replacer array index");

		var pretty = haxe.Json.stringify({one: {two: "three"}}, null, "\t");
		JsonParityAssert.isTrue(pretty.indexOf('\n\t"one": {') >= 0, "pretty object indent");
		JsonParityAssert.isTrue(pretty.indexOf('\n\t\t"two": "three"') >= 0, "pretty nested indent");

		var classJson = haxe.Json.stringify(new JsonParityChild(), "\t");
		JsonParityAssert.equal('{\n\t"anyVar": null\n}', classJson, "class field pretty printing");

		var invalidRaised = false;
		try {
			haxe.Json.parse('hello":"world"');
		} catch (_:Dynamic) {
			invalidRaised = true;
		}
		JsonParityAssert.isTrue(invalidRaised, "invalid JSON must raise");

		// Haxe's parser (`haxe --interp`) and JavaScript's reject comments and
		// unknown string escapes. Before json 3.0 the json gem accepts comments by
		// default, and before json 2.17 it reads `\x` as `x`.
		assertRejects('{/*c*/"a":1}', "block comment");
		assertRejects('{"a":1 // c\n}', "line comment");
		assertRejects('/*c*/[1]', "leading comment");
		assertRejects('[1]/*c*/', "trailing comment");
		assertRejects('{/* " */"a":1}', "comment holding a quote");
		assertRejects('["\\x"]', "unknown escape");
		assertRejects('{"k\\x":1}', "unknown escape in a key");
		// Other JSON extensions that both Ruby's parser and Haxe's reject.
		assertRejects('[NaN]', "NaN literal");
		assertRejects('[Infinity]', "Infinity literal");
		assertRejects('[-Infinity]', "negative Infinity literal");
		assertRejects('[1,]', "trailing comma in an array");
		assertRejects('{"a":1,}', "trailing comma in an object");
		assertRejects("['a']", "single-quoted string");
		assertRejects('{a:1}', "unquoted key");
		// A slash or an escaped backslash inside a string is ordinary JSON.
		var slashes:Dynamic = haxe.Json.parse('{"u":"http://x/*y*/","p":"a//b"}');
		JsonParityAssert.equal("http://x/*y*/", Reflect.field(slashes, "u"), "comment-like text in a string");
		JsonParityAssert.equal("a//b", Reflect.field(slashes, "p"), "double slash in a string");
		JsonParityAssert.equal("\\x", haxe.Json.parse('"\\\\x"'), "escaped backslash before x");
		JsonParityAssert.equal("/\\\x08\x0C\n\r\t\"é", haxe.Json.parse('"\\/\\\\\\b\\f\\n\\r\\t\\"\\u00e9"'), "every valid escape");

		Sys.println("json-parity ok");
	}

	static function assertRejects(text:String, label:String):Void {
		var raised = false;
		try {
			haxe.Json.parse(text);
		} catch (_:Dynamic) {
			raised = true;
		}
		JsonParityAssert.isTrue(raised, '${label} must raise');
	}

	static function assertStableRoundTrip(value:Dynamic):Void {
		var encoded = haxe.Json.stringify(value);
		JsonParityAssert.equal(encoded, haxe.Json.stringify(haxe.Json.parse(encoded)), "structured round trip");
	}
}

/** Small assertion surface owned by the standalone broader-suite fixture. */
private class JsonParityAssert {
	public static function equal<T>(expected:T, actual:T, label:String):Void {
		if (actual != expected) {
			throw 'json parity failed: ${label}; expected ${expected}, got ${actual}';
		}
	}

	public static function isTrue(condition:Bool, label:String):Void {
		if (!condition) {
			throw 'json parity failed: ${label}';
		}
	}
}

@:keep
private class JsonParityParent {
	function anyFunc():Void {}

	public function new() {}
}

@:keep
private class JsonParityChild extends JsonParityParent {
	var anyVar:String = null;
}

private enum JsonParityChoice {
	First;
	Second;
}
