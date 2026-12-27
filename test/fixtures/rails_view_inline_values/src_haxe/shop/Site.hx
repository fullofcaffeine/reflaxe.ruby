package shop;

import shop.Color;

typedef SiteLocals = {
	var website:String;
	var count:Int;
	var open:Bool;
	var color:Color;
	var item:{sub:{name:String}};
	var tags:Array<String>;
}

/** Inline functions that read an argument once, more than once, and through a cast. **/
abstract Site(String) {
	public inline function new(value:String) {
		this = value;
	}

	public static inline function once(value:String):String {
		return "<" + value + ">";
	}

	public static inline function twice(value:String):String {
		return value + "," + value;
	}

	public static inline function nested(value:String):String {
		return once(twice(value));
	}

	public static inline function early(value:String):String {
		if (value == "") {
			return "none";
		}
		return value + "!";
	}

	public static inline function changed(value:String):String {
		value += "!";
		value += "?";
		return value + value;
	}

	public static inline function product(first:Int, second:Int):Int {
		return first + second * first;
	}

	/** The argument has the name of a partial local. **/
	public static inline function shadow(count:String, website:String):String {
		var tags = website + count;
		return tags + tags + website;
	}

	public static inline function fromLocals(locals:SiteLocals):String {
		if (locals.open) {
			return locals.website + locals.website + locals.count;
		}
		return "closed";
	}

	@:from public static inline function of(value:String):Site {
		return new Site(value);
	}

	@:to public inline function text():String {
		return "site:" + this + this;
	}

	public inline function host():String {
		return this.split(".")[0] + "|" + this;
	}
}
