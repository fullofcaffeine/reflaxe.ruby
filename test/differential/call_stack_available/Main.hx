// The usual log line of a Haxe `catch`. The frames name generated Ruby files, so
// this program checks that there are frames and not what they say.
import haxe.CallStack;

class Main {
	static function fail():Void
		throw "boom";

	static function names(stack:Array<StackItem>, method:String):Bool {
		for (item in stack) {
			switch (item) {
				case FilePos(Method(_, name), file, line) if (name == method && file.length > 0 && line > 0):
					return true;
				case _:
			}
		}
		return false;
	}

	static function main() {
		Sys.println(CallStack.exceptionStack().length);
		try {
			fail();
		} catch (e:Dynamic) {
			Sys.println("error: " + e);
			Sys.println(names(CallStack.exceptionStack(), "fail"));
			Sys.println(CallStack.toString(CallStack.exceptionStack()).indexOf("Called from ") != -1);
		}
		Sys.println(names(CallStack.callStack(), "main"));
		Sys.println(CallStack.toString(CallStack.callStack()).split("\n").length > 1);
	}
}
