package reflaxe.ruby.rails;

/** One validated entry of `.railshx/manifest.json`. **/
typedef RailsOwnershipManifestOutput = {
	output:String,
	kind:String,
	source:String,
	sha256:String
}

/** The entries of a manifest, or the reason why it cannot prove ownership. **/
enum RailsOwnershipManifestRead {
	Valid(outputs:Array<RailsOwnershipManifestOutput>);
	Invalid(message:String);
}

/**
	Reads `.railshx/manifest.json` with the rules of `read_manifest` in
	`lib/hxruby/generators/common.rb`, so the compiler and the `hxruby` Rake
	tasks and generators accept and reject the same files.

	Why: the manifest decides which existing files a compile may replace, and
	`hxruby:check`/`hxruby:clean` act on every entry. The compiler first found
	an entry by a substring search of the text and later parsed it but checked
	only the field types, while the Ruby reader checks every path and checksum.
	A manifest that one side rejected could prove ownership to the other.

	The rules, in the order that both readers apply them:

	1. the text is JSON and its root is an object;
	2. `version` is 1;
	3. `outputs` is an array;
	4. each entry is an object whose `output` is a string and a safe relative
	   path (forward slashes, not absolute, no `//`, no `..`, no `.` segment),
	   whose `output` is not listed twice, and whose `sha256` is 64 lowercase
	   hex digits.

	Other keys are allowed and ignored, as in Ruby. `kind` and `source` are
	copied when they are strings. The messages repeat the Ruby ones after the
	manifest path. `test/rails_output_ownership/manifest_contract.json` lists
	the cases, and both `RailsOwnershipManifestTestMain` and
	`test/generators/common_test.rb` run them.

	The module is pure (no `haxe.macro.Context`), so the cases run in the
	interpreter; `RailsOutputOwnership` turns `Invalid` into a fatal error.
**/
class RailsOwnershipManifest {
	public static inline final VERSION = 1;

	static final SHA256 = ~/^[0-9a-f]{64}$/;

	/** Validates the manifest `text`. `path` only names the file in messages. **/
	public static function parse(text:String, path:String):RailsOwnershipManifestRead {
		// `haxe.Json.parse` is the external JSON boundary. Its untyped value
		// stays inside this function: each field is read with `Reflect.field`,
		// checked with `Type.typeof`/`Std.isOfType`, and only checked strings
		// are copied into typed entries.
		var parsed:Dynamic;
		try {
			parsed = haxe.Json.parse(text);
		} catch (error:haxe.Exception) {
			return invalid(path, error.message);
		}
		if (!isObject(parsed)) {
			return invalid(path, "root must be an object");
		}
		var version:Dynamic = Reflect.field(parsed, "version");
		if (!isVersion(version)) {
			return Invalid("Unsupported RailsHx manifest version " + haxe.Json.stringify(version) + " in " + path + "; this compiler supports version "
				+ VERSION + ".");
		}
		var outputs:Dynamic = Reflect.field(parsed, "outputs");
		if (!Std.isOfType(outputs, Array)) {
			return invalid(path, "outputs must be an array");
		}
		var entries:Array<Dynamic> = outputs;
		var seen = new Map<String, Bool>();
		var result:Array<RailsOwnershipManifestOutput> = [];
		for (index in 0...entries.length) {
			var entry:Dynamic = entries[index];
			if (!isObject(entry)) {
				return invalid(path, "output entry " + index + " must be an object");
			}
			var output:Dynamic = Reflect.field(entry, "output");
			if (!Std.isOfType(output, String)) {
				return invalid(path, "output entry " + index + " must contain a string output");
			}
			var pathProblem = relativePathProblem(output);
			if (pathProblem != null) {
				return invalid(path, "output entry " + index + ": manifest output " + pathProblem);
			}
			if (seen.exists(output)) {
				return invalid(path, "duplicate output " + haxe.Json.stringify(output));
			}
			seen.set(output, true);
			var sha256:Dynamic = Reflect.field(entry, "sha256");
			if (!Std.isOfType(sha256, String) || !SHA256.match(sha256)) {
				return invalid(path, "output entry " + index + " must contain a lowercase SHA-256");
			}
			var kind:Dynamic = Reflect.field(entry, "kind");
			var source:Dynamic = Reflect.field(entry, "source");
			result.push({
				output: output,
				kind: Std.isOfType(kind, String) ? kind : "file",
				source: Std.isOfType(source, String) ? source : "",
				sha256: sha256
			});
		}
		return Valid(result);
	}

	/**
		Why `value` is not a safe relative path, or null. The checks and their
		order are those of `safe_relative_path` in `common.rb`: surrounding
		white space and trailing slashes are ignored for the check only.
	**/
	public static function relativePathProblem(value:String):Null<String> {
		var raw = StringTools.trim(value);
		if (raw.indexOf("\\") != -1) {
			return "must use forward-slash relative paths";
		}
		var normalized = raw;
		while (StringTools.endsWith(normalized, "/")) {
			normalized = normalized.substr(0, normalized.length - 1);
		}
		if (normalized == ""
			|| StringTools.startsWith(normalized, "/")
			|| normalized.indexOf("//") != -1
			|| normalized.indexOf("..") != -1) {
			return "must be a safe relative path";
		}
		for (segment in normalized.split("/")) {
			if (segment == "" || segment == "." || segment == "..") {
				return "must not contain empty, '.', or '..' segments";
			}
		}
		return null;
	}

	static function invalid(path:String, reason:String):RailsOwnershipManifestRead {
		return Invalid("Invalid RailsHx manifest " + path + ": " + reason);
	}

	static function isObject(value:Dynamic):Bool {
		return Type.typeof(value) == TObject;
	}

	/** Ruby compares with `==`, so the JSON numbers `1` and `1.0` are both version 1. **/
	static function isVersion(value:Dynamic):Bool {
		return switch (Type.typeof(value)) {
			case TInt | TFloat:
				var number:Float = value;
				number == VERSION;
			case _:
				false;
		}
	}
}
