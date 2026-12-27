import sys.FileSystem;

// sys.FileSystem with a path that does not exist (bead haxe_ruby-jlqg.111).
// `isDirectory` of such a path is not here: the interpreter returns false, and the Ruby target
// throws, as the API of Haxe says. test/filesystem_parity checks that.
class Main {
	static function result(name:String, call:() -> String):Void {
		var text = try call() catch (error:haxe.Exception) "throws";
		Sys.println(name + ": " + text);
	}

	static function main() {
		var missing = "no-such-directory/file";
		var file = "file_system_missing_path.tmp";
		sys.io.File.saveContent(file, "x");
		result("exists", () -> Std.string(FileSystem.exists(missing)));
		result("exists empty", () -> Std.string(FileSystem.exists("")));
		result("isDirectory file", () -> Std.string(FileSystem.isDirectory(file)));
		result("isDirectory directory", () -> Std.string(FileSystem.isDirectory(".")));
		result("stat", () -> Std.string(FileSystem.stat(missing).size));
		result("readDirectory", () -> Std.string(FileSystem.readDirectory(missing).length));
		result("readDirectory file", () -> Std.string(FileSystem.readDirectory(file).length));
		result("fullPath", () -> FileSystem.fullPath(missing));
		result("absolutePath", () -> Std.string(StringTools.endsWith(FileSystem.absolutePath(missing), "/" + missing)));
		result("deleteFile", () -> {
			FileSystem.deleteFile(missing);
			"deleted";
		});
		result("deleteDirectory", () -> {
			FileSystem.deleteDirectory(missing);
			"deleted";
		});
		result("rename", () -> {
			FileSystem.rename(missing, "other");
			"renamed";
		});
		FileSystem.deleteFile(file);
	}
}
