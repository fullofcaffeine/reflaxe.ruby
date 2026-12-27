package rails.action_controller;

/**
	One value in the JSON body of a request, with its place in the body.

	`jsonBody(OrderRequest)` of `ControllerDsl` writes the calls of this class, one
	for each field of the typedef. Each method gives a value of its Haxe type or
	throws `BadRequest`, which names the place: `lines[1].count must be a whole
	number`. The message never has the value itself, because a body can hold a
	password.

	Boundary: the body comes from outside, so `value` is `Dynamic`. It is private,
	and only a method that has checked it gives it to other code.

	The Ruby name has no module: `Rails::ActionController` would hide the constant
	`ActionController` from the code of Rails itself.
**/
@:native("RailsHxJsonBody")
@:rubyAllowRaw
class JsonBody {
	final value:Dynamic;
	final path:String;

	function new(value:Dynamic, path:String) {
		this.value = value;
		this.path = path;
	}

	/** The body of a request, which must be an object. **/
	public static function of(request:Request):JsonBody {
		return new JsonBody(sent(request), "");
	}

	/** The body when it is not an object, such as a list. Rails keeps it under the key `_json`. **/
	public static function ofOther(request:Request):JsonBody {
		return new JsonBody(untyped __ruby__("{0}[\"_json\"]", sent(request)), "");
	}

	/**
		The keys that the client sent. `request.request_parameters` can have one more:
		`wrap_parameters` of Rails, which is on for JSON, adds a copy of the body under
		the name of the controller. A request without that stored value reads the body
		again, with the parser and the checks of Rails.

		Only a JSON content type counts. A page of another site can send a form or a
		`text/plain` body with the cookies of the user, and a browser does not ask first.
	**/
	static function sent(request:Request):Dynamic {
		if (untyped __ruby__("{0}.content_mime_type&.symbol != :json", request)) {
			throw new BadRequest("The request has no JSON body");
		}
		return untyped __ruby__("{0}.class.new({0}.env.except(\"action_dispatch.request.request_parameters\")).request_parameters", request);
	}

	/** The value of a key of this object. A missing key has the value null. **/
	public function field(name:String):JsonBody {
		if (!isObject()) {
			throw wrong("an object");
		}
		return new JsonBody(untyped __ruby__("{0}[{1}]", value, name), path == "" ? name : path + "." + name);
	}

	public function string():String {
		return Std.isOfType(value, String) ? value : throw wrong("a string");
	}

	public function bool():Bool {
		return Std.isOfType(value, Bool) ? value : throw wrong("true or false");
	}

	/** JSON has one kind of number, so `2.0` is a whole number too. **/
	public function int():Int {
		return Std.isOfType(value, Int) ? Std.int(value) : throw wrong("a whole number");
	}

	/** `1e999` is JSON too, and Ruby reads it as infinity, which no JSON answer can hold. **/
	public function float():Float {
		if (Std.isOfType(value, Float)) {
			var number:Float = untyped __ruby__("{0}.to_f", value);
			if (Math.isFinite(number)) {
				return number;
			}
		}
		throw wrong("a number");
	}

	/** One of the values of an enum abstract. **/
	public function oneOf<T>(values:Array<T>):T {
		for (known in values) {
			if (known == value) {
				return known;
			}
		}
		throw wrong("one of " + values.join(", "));
	}

	public function list<T>(read:JsonBody->T):Array<T> {
		if (!Std.isOfType(value, Array)) {
			throw wrong("a list");
		}
		var items:Array<Dynamic> = value;
		return [
			for (index in 0...items.length)
				read(new JsonBody(items[index], path + "[" + index + "]"))
		];
	}

	/** An object with any keys, such as a count for each day. **/
	public function map<T>(read:JsonBody->T):haxe.DynamicAccess<T> {
		if (!isObject()) {
			throw wrong("an object");
		}
		var keys:Array<String> = untyped __ruby__("{0}.keys", value);
		var result = new haxe.DynamicAccess<T>();
		for (key in keys) {
			result[key] = read(field(key));
		}
		return result;
	}

	/** Null for null and for a missing key. **/
	public function optional<T>(read:JsonBody->T):Null<T> {
		return value == null ? null : read(this);
	}

	function isObject():Bool {
		return untyped __ruby__("{0}.is_a?(Hash)", value);
	}

	function wrong(expected:String):BadRequest {
		var place = path == "" ? "The JSON body" : path;
		return new BadRequest(value == null ? place + " is missing: it must be " + expected : place + " must be " + expected);
	}
}

/**
	The body that `jsonBody(T)` reads. Haxe splits the structure of the result into
	single locals, so only the type of the `body` local still names `T`.
	`RailsJsonApis` compares it with what the client sends.
**/
@:noCompletion
typedef JsonBodyOf<T> = JsonBody;
