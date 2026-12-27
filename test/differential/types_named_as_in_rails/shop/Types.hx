package shop;

abstract Sql(String) {
	public function new(s:String)
		this = s;

	public static function unsafe(a:String):String
		return "sql:" + a;

	public static function raw(a:String):String
		return "raw:" + a;

	public function text():String
		return "t" + this;
}

abstract Symbol(String) {
	public function new(s:String)
		this = s;

	public static function of(a:String):String
		return "sym:" + a;

	public static function make(a:String):String
		return "mk:" + a;

	@:from public static function fromString(s:String):Symbol
		return new Symbol("f" + s);

	@:to public function toString():String
		return "<" + this + ">";
}

abstract Attachments(Array<String>) {
	public function new()
		this = [];

	public function add(n:String, v:String):Int
		return this.push(n + v);

	public function inlineFile(n:String):Int
		return this.push(n);

	public function size():Int
		return this.length;
}

abstract SignedId(String) {
	public function new(s:String)
		this = s;

	public function value():String
		return "id" + this;

	public static function find(s:String):String
		return "find" + s;
}

abstract Attachable(String) {
	public function new(s:String)
		this = s;

	public static function attach(s:String):String
		return "at" + s;

	public static function file(s:String):String
		return "file" + s;

	@:to public function out():String
		return "o" + this;
}

abstract AttachmentValue(String) {
	public function new(s:String)
		this = s;

	public static function content(s:String):String
		return "c" + s;
}

abstract Slot(String) {
	public function new(s:String)
		this = s;

	public function content():String
		return "slot" + this;
}

class ProjectionRuntime {
	public static function pluck(a:String):String
		return "p" + a;
}

class Assert {
	public static function equals(a:Int, b:Int):String
		return "eq" + (a == b);
}

class Notifications {
	public static function instrument(a:String):String
		return "n" + a;
}
