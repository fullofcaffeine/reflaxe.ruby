// The type is erased, but Ruby already defines the constant. A checked cast
// must still reject an integer, even though RubyHx emits no class here.
@:native("String")
@:rubyNoEmit
class NativeText {}

class Main {
	static function main() {
		Sys.println(Std.isOfType("text", NativeText));
		var text = cast("text", NativeText);
		Sys.println(text != null);
		try {
			var invalid = cast(42, NativeText);
			Sys.println(invalid != null);
		} catch (message:String) {
			Sys.println(message);
		}
	}
}
