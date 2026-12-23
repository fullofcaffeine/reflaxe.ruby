import haxe.Resource;

// haxe.Resource in a build with embedded files (bead haxe_ruby-jlqg.110). `Embed` adds them as
// `--resource file@name` does, because this lane passes no arguments to the compiler.
class Main {
	static function main() {
		Embed.files();
		// The order of the names is not a part of the API.
		var names = Resource.listNames();
		names.sort((a, b) -> Reflect.compare(a, b));
		Sys.println(names.join(","));
		Sys.println(Resource.getString("text"));
		Sys.println(Resource.getString("empty") == "");
		Sys.println(Resource.getBytes("binary").toHex());
		Sys.println(Resource.getString("missing") == null);
		Sys.println(Resource.getBytes("missing") == null);
	}
}
