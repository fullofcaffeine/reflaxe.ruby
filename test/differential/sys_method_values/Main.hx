import sys.FileSystem;
import sys.io.File;
import sys.io.FileSeek;

// Only callbacks need a runtime home. A static initializer must see it too.
class Main {
	static final exists = FileSystem.exists;

	static function main() {
		// The module holding callbacks is not the Haxe type or an enum.
		Sys.println(Type.resolveEnum("sys.FileSystem") == null);
		Sys.println(Type.resolveEnum("sys.io.File") == null);
		var again = FileSystem.exists;
		Sys.println(exists == again);
		Sys.println(exists != again);
		Sys.println([exists].contains(again));
		Sys.println([exists].indexOf(again));
		Sys.println(Reflect.compare(exists, again));
		Sys.println(Reflect.compareMethods(exists, again));
		var check = (path:String) -> {
			var nested = FileSystem.exists;
			return nested(path) && exists(path);
		}

		var dir = "sys_method_values.tmp";
		var path = dir + "/a";
		var other = dir + "/b";
		var create = FileSystem.createDirectory;
		var isDir = FileSystem.isDirectory;
		var absolute = FileSystem.absolutePath;
		var full = FileSystem.fullPath;
		var list = FileSystem.readDirectory;
		var stat = FileSystem.stat;
		var rename = FileSystem.rename;
		var save = File.saveContent;
		var read = File.getContent;
		var copy = File.copy;
		create(dir);
		Sys.println(isDir(dir));
		Sys.println(full(dir) == full(absolute(dir)));
		save(path, "abc");
		Sys.println(check(path));
		rename(path, other);
		Sys.println(list(dir));
		copy(other, path);
		Sys.println(read(path));

		var getBytes = File.getBytes;
		var saveBytes = File.saveBytes;
		var write = File.write;
		var append = File.append;
		var update = File.update;
		var open = File.read;
		var bytes = getBytes(path);
		saveBytes(other, bytes);
		Sys.println(stat(other).size);
		var out = write(path, false);
		Sys.println(out.writeBytes(bytes, 0, 2));
		out.close();
		var extra = append(path);
		extra.writeByte(99);
		extra.close();
		var edit = update(path);
		edit.writeByte(65);
		edit.close();
		var input = open(path);
		input.seek(1, FileSeek.SeekBegin);
		Sys.println(input.readByte());
		input.close();
		Sys.println(read(path));

		var remove = FileSystem.deleteFile;
		var removeDir = FileSystem.deleteDirectory;
		remove(path);
		remove(other);
		removeDir(dir);
		Sys.println(exists(path));
		var missing = try read(path) catch (error:haxe.Exception) "missing";
		Sys.println(missing);
	}
}
