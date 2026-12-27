package haxe;

import haxe.CallStack.StackItem;

/** One line of a Ruby backtrace, as `HXRuby.stack_frames` reads it. **/
typedef RubyStackFrame = {
	/** The Ruby class or module. Null before Ruby 3.4, which does not write it. **/
	var owner:Null<String>;

	/** The Ruby method. Null for the code of a file. **/
	var method:Null<String>;

	var file:String;
	var line:Int;
}

/**
	The Ruby side of `haxe.CallStack`.

	Haxe declares this class for each target to write. Without it,
	`CallStack.exceptionStack()` raised `NameError` inside the `catch` that wanted
	to print the stack.

	A frame names the generated Ruby: the file, the line, and the Ruby method. That
	is a true answer without a source map. With `-D reflaxe_ruby_source_map`,
	`hxruby/source_map.rb` changes `HXRuby.stack_frames`, and a frame of the
	application then has its Haxe file and line (docs/debugging.md).

	Each function is inline, so the code goes into `haxe.CallStack` and a program
	that does not use it gets no Ruby class.
**/
@:dox(hide)
@:noCompletion
@:rubyNoEmit
class NativeStackTrace {
	/** Nothing to keep: Ruby holds the exception that a `rescue` handles in `$!`. **/
	public static inline function saveStack(exception:Any):Void {}

	/** The lines of the code that called `CallStack.callStack()`. **/
	public static inline function callStack():Array<String> {
		return untyped __ruby__("(caller || [])");
	}

	/** The lines of the exception that the running `catch` handles, or none outside a `catch`. **/
	public static inline function exceptionStack():Array<String> {
		return untyped __ruby__("($!&.backtrace || [])");
	}

	public static inline function toHaxe(nativeStackTrace:Array<String>, skip:Int = 0):Array<StackItem> {
		return [
			for (frame in frames(nativeStackTrace.slice(skip)))
				FilePos(frame.method == null ? null : Method(frame.owner, frame.method), frame.file, frame.line)
		];
	}

	static inline function frames(lines:Array<String>):Array<RubyStackFrame> {
		return untyped __ruby__("HXRuby.stack_frames({0})", lines);
	}
}
