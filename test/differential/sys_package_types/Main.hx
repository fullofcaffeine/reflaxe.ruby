import sys.Custom;

class Main {
	static function main() {
		var item:Label = new Custom();
		Sys.println(item.label());
		Sys.println(Kind.Part);

		new sys.Haxe();
		new sys.io.Sys();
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
