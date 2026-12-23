package haxe;

import haxe.crypto.Base64;
import haxe.io.Bytes;

/**
	Ruby implementation of `haxe.Resource`: the files of `--resource file@name`.

	Why this override exists: the upstream class gets its list in `__init__`,
	and Ruby output has no `__init__`. The list stayed null, and each function
	raised. Here the list is a static variable. The compiler lowers
	`__resources__()` to an array with one `[name, data]` pair for each file, the
	data in Base64, or to `[]` when the build has no such file.
**/
class Resource {
	static final content:Array<Array<String>> = untyped __resources__();

	/** The names of all embedded files, sorted. **/
	public static function listNames():Array<String> {
		return [for (entry in content) entry[0]];
	}

	/** The text of the file `name`, or null when there is no such file. **/
	public static function getString(name:String):String {
		var data = getBytes(name);
		return data == null ? null : data.toString();
	}

	/** The bytes of the file `name`, or null when there is no such file. **/
	public static function getBytes(name:String):Bytes {
		for (entry in content) {
			if (entry[0] == name) {
				return Base64.decode(entry[1]);
			}
		}
		return null;
	}
}
