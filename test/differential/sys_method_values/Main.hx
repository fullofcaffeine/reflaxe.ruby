import sys.FileSystem;
import sys.io.File;
import sys.io.FileSeek;

// A method value has to work without a Ruby class for either stateless facade.
class Main {
	static function main() {
		var path = "sys_method_values.tmp";
		var exists = FileSystem.exists;
		var save = File.saveContent;
		var read = File.getContent;
		var open = File.read;
		save(path, "abc");
		Sys.println(exists(path));
		Sys.println(read(path));
		Sys.println(Reflect.compareMethods(exists, FileSystem.exists));
		var input = open(path);
		input.seek(1, FileSeek.SeekBegin);
		Sys.println(input.readByte());
		input.close();
		FileSystem.deleteFile(path);
		Sys.println(exists(path));
	}
}
