// Checks the Ruby method calls that the compiler adds itself (raise, require_relative) where a Haxe name hides them.
// A local named raise makes a bare Ruby `raise` a read of the local, so the exception of an unmatched catch was lost.
// A member named raise took the error of an inline sys.FileSystem function. An inherited static requireRelative took
// the line that loads a nested enum. From haxe_ruby-jlqg.31; the members of sys_kernel_shadowing are close relatives.
class Loader {
	public static function requireRelative(path:String):Int {
		Sys.println("Loader.requireRelative " + path);
		return 1;
	}
}

class Files {
	public static function raise(error:String, path:String):String {
		Sys.println("Files.raise " + path);
		return "none";
	}

	public static function count(path:String):String {
		try {
			return "entries " + sys.FileSystem.readDirectory(path).length;
		} catch (e:Dynamic) {
			return "missing";
		}
	}
}

class Main {
	static function localName():String {
		var raise = 1;
		try {
			try {
				throw "first";
			} catch (e:Int) {
				return "Int";
			}
		} catch (e:String) {
			return e + raise;
		}
		return "lost";
	}

	static function inClosure():String {
		var run = (raise:Int) -> {
			try {
				try {
					throw "second";
				} catch (e:Int) {
					return "Int";
				}
			} catch (e:String) {
				return e + raise;
			}
			return "lost";
		};
		return run(2);
	}

	static function withoutLocal():String {
		try {
			try {
				throw "third";
			} catch (e:Int) {
				return "Int";
			}
		} catch (e:String) {
			return e;
		}
		return "lost";
	}

	static function main():Void {
		Sys.println(localName());
		Sys.println(inClosure());
		Sys.println(withoutLocal());
		Sys.println(Files.count("no/such/directory"));
		Sys.println(Files.raise("e", "called"));
		Sys.println(Plugin.modes());
		Sys.println(Plugin.requireAgain());
	}
}
