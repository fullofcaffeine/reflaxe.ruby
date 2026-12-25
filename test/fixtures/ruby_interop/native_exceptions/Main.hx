// Ruby exceptions in a Haxe `catch`. A wildcard catches `StandardError`; an
// exception outside it goes through, and a catch that names it gets it.

@:native("NotImplementedError")
extern class NotImplemented extends ruby.Exception {}

@:native("KeyError")
extern class KeyError extends ruby.StandardError {}

class Main {
	static function missing():Void
		untyped __ruby__("raise NotImplementedError, 'not here'");

	static function noKey():Void
		untyped __ruby__("raise KeyError, 'no key'");

	static function wildcard(action:Void->Void):String {
		try {
			action();
		} catch (error:Dynamic) {
			// An untyped `message` is the text, and not the Ruby method.
			return "wildcard: " + error.message;
		}
		return "nothing";
	}

	static function named(action:Void->Void):String {
		try {
			action();
		} catch (error:String) {
			return "text: " + error;
		} catch (error:NotImplemented) {
			return "named: " + error.message();
		} catch (error:Dynamic) {
			return "wildcard: " + error;
		}
		return "nothing";
	}

	static function everything(action:Void->Void):String {
		try {
			action();
		} catch (error:KeyError) {
			return "key: " + error.message();
		} catch (error:ruby.Exception) {
			return "everything: " + error.message();
		}
		return "nothing";
	}

	static function main() {
		Sys.println(wildcard(noKey));
		Sys.println(wildcard(() -> throw new haxe.Exception("haxe")));
		Sys.println(named(missing));
		Sys.println(named(() -> throw "plain"));
		Sys.println(named(() -> throw 5));
		Sys.println(everything(noKey));
		Sys.println(everything(missing));
		// The wildcard lets it through.
		Sys.println(everything(() -> Sys.println(wildcard(missing))));
	}
}
