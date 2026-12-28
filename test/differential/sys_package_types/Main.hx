import sys.Custom;

// Both packages declare READ. The callback must only define its own READ.
class READ {
	public function new() {}
}

class Main {
	static function main() {
		var item:Label = new Custom();
		Sys.println(item.label());
		Sys.println(Kind.Part);

		new sys.Haxe();
		new sys.io.Sys();
		new READ();
		new sys.io.Sys.READ();
		var absolute = sys.FileSystem.absolutePath;
		var read = sys.io.File.read;
		var file = "sys_package_types.tmp";
		sys.io.File.saveContent(file, "a");
		var input = read(absolute(file));
		Sys.println(input.readByte());
		input.close();
		sys.FileSystem.deleteFile(file);
	}
}
