// The type is erased, but Ruby already defines the constant. A checked cast
// must still reject an integer, even though RubyHx emits no class here.

@:native("String")
@:rubyNoEmit
class NativeText {}

// A marker interface participates in Haxe typing only. Ruby must neither
// load its file nor include a missing module.

@:rubyNoEmit
interface Marker {}

class Main extends NativeText implements Marker {
	static function checked<T:Marker>(value:T):Marker {
		return cast(value, Marker);
	}

	static function main() {
		var marker:Null<Marker> = null;
		Sys.println(cast(marker, Marker) == null && checked(marker) == null);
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
