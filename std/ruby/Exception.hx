package ruby;

/**
	Typed extern for Ruby's `Exception`, the root of every Ruby exception.

	A Haxe `catch (e:Dynamic)` and `catch (e:haxe.Exception)` catch what a plain
	Ruby `rescue` catches: `StandardError` and its subclasses. An exception outside
	them, such as `NotImplementedError`, `Interrupt`, or `SystemExit`, goes through.
	To catch one, name it:

	```haxe
	@:native("NotImplementedError")
	extern class NotImplemented extends ruby.Exception {}
	```

	`catch (e:NotImplemented)` then emits `rescue StandardError,
	NotImplementedError`. `catch (e:ruby.Exception)` catches everything, and so
	also Ctrl-C and `exit`: throw the value again, or use a smaller class.
**/
@:native("Exception")
extern class Exception {
	/** The text of the exception. **/
	public function message():String;
}
