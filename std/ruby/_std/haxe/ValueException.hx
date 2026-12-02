package haxe;

/**
	Ruby target contract for the carrier of a thrown value that is not an
	exception, for example `throw "text"` or `throw 42`.

	Ownership: implemented by `HxValueException` in
	`runtime/hxruby/hx_exception.rb`, a subclass of `HxException`. The compiler
	creates it at the throw boundary; `catch (e:Dynamic)` and catches of the
	value's own type receive `value` again, while `catch (e:haxe.Exception)` and
	`catch (e:haxe.ValueException)` receive the carrier.
**/
@:native("HxValueException")
extern class ValueException extends Exception {
	/** The thrown value. **/
	public var value(default, null):Any;

	public function new(value:Any, ?previous:Exception, ?native:Any):Void;
}
