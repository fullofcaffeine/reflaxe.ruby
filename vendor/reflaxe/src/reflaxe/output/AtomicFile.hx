package reflaxe.output;

#if (macro || reflaxe_runtime)

import haxe.io.Bytes;
import haxe.io.Path;
import sys.FileSystem;
import sys.io.File;

/**
	Writes a file in one step: the bytes go to a new file in the same directory,
	which then takes the place of the old one.

	Why: a program that reads the output while Haxe compiles, such as a Rails
	server that reloads, must not see half a file. And `File.saveContent` follows
	a symbolic link: one that appears after the check of the output paths would
	send the bytes somewhere else. A rename replaces the link.
**/
class AtomicFile {
	public static function save(path: String, content: Bytes): Void {
		final temporary = temporaryPath(path);
		try {
			File.saveBytes(temporary, content);
			keepMode(path, temporary);
			FileSystem.rename(temporary, path);
		} catch(error: haxe.Exception) {
			if(FileSystem.exists(temporary)) {
				FileSystem.deleteFile(temporary);
			}
			throw error;
		}
	}

	/** A name that no other program can expect. Its extension keeps loaders and watchers of `.rb` files away. **/
	static function temporaryPath(path: String): String {
		return Path.join([
			Path.directory(path),
			"." + Path.withoutDirectory(path) + "." + StringTools.hex(Std.random(0x3FFFFFFF)) + StringTools.hex(Std.random(0x3FFFFFFF)) + ".tmp"
		]);
	}

	/** A file that an app made executable stays so. **/
	static function keepMode(path: String, temporary: String): Void {
		#if eval
		if(!FileSystem.exists(path)) return;
		final mode = FileSystem.stat(path).mode & 0x1FF;
		if(mode != FileSystem.stat(temporary).mode & 0x1FF) {
			eval.luv.File.FileSync.chmod(temporary, [NUMERIC(mode)]).resolve();
		}
		#end
	}
}

#end
