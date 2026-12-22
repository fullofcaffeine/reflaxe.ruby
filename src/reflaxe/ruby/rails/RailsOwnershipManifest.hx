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

	1. the bytes are UTF-8, the text is JSON, and its root is an object;
	2. `version` is 1;
	3. `outputs` is an array;
	4. each entry is an object whose `output` is a string and a safe relative
	   path (no NUL, forward slashes, not absolute, no `//`, no `.` or `..`
	   segment), whose `output` is not listed twice, and whose `sha256` is 64
	   lowercase hex digits.

	Two shapes that released versions wrote are accepted:

	- A repeated output when both entries come from the compiler. Releases
	  v1.26.1 to v1.43.4 recorded a path twice when a class compiled to a path
	  that the compiler also writes itself, for example
	  `config/initializers/hxruby_autoload.rb` with
	  `-D reflaxe_ruby_rails_output_root=config`. Both entries prove the same
	  ownership, so the first one is kept, and the next compile records the
	  path once. A `db/migrate/` output is still refused, because there the
	  checksum decides what a compile may write.
	- A name that contains two dots (`src_haxe/a..b/Routes.hx`), which
	  `hxruby:routes OUTPUT=...` records. Only a whole `..` segment leaves the
	  root.

	The JSON parsers themselves differ on text that no RailsHx version writes:
	the Haxe parser accepts raw control characters and malformed `\u` escapes
	in strings, and nesting deeper than 100; the `json` gem refuses these, and
	refuses a repeated object key from version 3. The entry rules above apply
	to the parsed value in every case.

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

	/**
		The two entries that a migration ownership transfer
		(`hxruby:adopt --migrations --transfer`) records. The reviewed Haxe
		source is `src_haxe/migrations/<Class>.hx` with this kind and source;
		the migration has the `source` that the compiler records for the class
		`migrations.<Class>`. The values must stay equal to the `TRANSFER_*`
		constants of `lib/hxruby/generators/common.rb`.
	**/
	public static inline final TRANSFER_HAXE_DIRECTORY = "src_haxe/migrations/";

	public static inline final TRANSFER_HAXE_KIND = "haxe_migration_source";
	public static inline final TRANSFER_HAXE_SOURCE = "hxruby:adopt";
	public static inline final TRANSFER_MIGRATION_SOURCE_PREFIX = "@:railsMigration migrations.";
	public static inline final MIGRATION_DIRECTORY = "db/migrate/";

	/** Manifest `source` for compiler outputs that have no narrower Rails metadata source. **/
	public static inline final COMPILER_SOURCE = "reflaxe.ruby:compile";

	// Compiler lanes that used a metadata-specific `source` before every output
	// was recorded.
	static final COMPILER_SOURCE_PREFIXES = ["@:rails"];

	static final SHA256 = ~/^[0-9a-f]{64}$/;
	static final TRANSFER_CLASS = ~/^[A-Z][A-Za-z0-9]*$/;

	/** Validates the manifest `bytes`. `path` only names the file in messages. **/
	public static function parse(bytes:haxe.io.Bytes, path:String):RailsOwnershipManifestRead {
		// Decode here: `Bytes.toString` raises a catchable error for invalid
		// UTF-8, but a string operation on such text (`File.getContent` does not
		// check) raises an OCaml exception that `catch` does not see.
		var text:String;
		try {
			text = bytes.toString();
		} catch (_:haxe.Exception) {
			return invalid(path, "the file is not valid UTF-8");
		}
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
		// The entry that is kept for each output, for the repeated-output rule.
		var seen = new Map<String, RailsOwnershipManifestOutput>();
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
				return invalid(path, "output entry " + index + ": manifest output " + pathProblem + entryName(output));
			}
			var kind:Dynamic = Reflect.field(entry, "kind");
			var source:Dynamic = Reflect.field(entry, "source");
			var sourceText = Std.isOfType(source, String) ? source : "";
			var first = seen.get(output);
			if (first != null && !isReleasedRepeat(first, sourceText)) {
				return invalid(path, "duplicate output " + haxe.Json.stringify(output));
			}
			var sha256:Dynamic = Reflect.field(entry, "sha256");
			if (!Std.isOfType(sha256, String) || !isSha256(sha256)) {
				return invalid(path, "output entry " + index + " must contain a lowercase SHA-256" + entryName(output));
			}
			if (first != null) {
				continue;
			}
			var kept:RailsOwnershipManifestOutput = {
				output: output,
				kind: Std.isOfType(kind, String) ? kind : "file",
				source: sourceText,
				sha256: sha256
			};
			seen.set(output, kept);
			result.push(kept);
		}
		return Valid(result);
	}

	/** True when the compiler wrote the entry (`manifest_role` `:output` in `common.rb`). **/
	public static function isCompilerSource(source:String):Bool {
		if (source == COMPILER_SOURCE) {
			return true;
		}
		for (prefix in COMPILER_SOURCE_PREFIXES) {
			if (StringTools.startsWith(source, prefix)) {
				return true;
			}
		}
		return false;
	}

	/** The repeated output that released compilers wrote; see the class comment. **/
	static function isReleasedRepeat(first:RailsOwnershipManifestOutput, source:String):Bool {
		return isCompilerSource(first.source) && isCompilerSource(source) && !StringTools.startsWith(first.output, MIGRATION_DIRECTORY);
	}

	/** The length check is needed because `$` also matches before a last newline. **/
	static function isSha256(value:String):Bool {
		return value.length == 64 && SHA256.match(value);
	}

	static function entryName(output:String):String {
		return " (output " + haxe.Json.stringify(output) + ")";
	}

	/**
		The migration entries of `outputs` that a migration ownership transfer
		moved to RailsHx, in manifest order.

		A transfer records no marker of its own: it records the migration with
		the entry that the compiler records for its class, so that an ordinary
		compile accepts the file as its own output. The transfer is the pair: a
		`db/migrate/` entry whose `source` is `@:railsMigration migrations.<Class>`,
		and a `src_haxe/migrations/<Class>.hx` entry with kind
		`haxe_migration_source` and source `hxruby:adopt`. Only the transfer
		writes that Haxe entry (the migration generator records
		`hxruby:migration`), so manifests from the first release of the transfer
		are recognized without a migration. The compiler keeps the `kind` and
		`source` of a transferred migration entry, so the pair stays intact
		when the Haxe class moves.

		`RailsOutputOwnership` stops a compile that would change or drop such a
		migration, and `hxruby:clean` keeps it (`transferred_migration_outputs`
		in `common.rb` applies the same rule).
	**/
	public static function transferredMigrations(outputs:Array<RailsOwnershipManifestOutput>):Array<RailsOwnershipManifestOutput> {
		var transferredClasses = new Map<String, Bool>();
		for (entry in outputs) {
			if (entry.kind != TRANSFER_HAXE_KIND
				|| entry.source != TRANSFER_HAXE_SOURCE
				|| !StringTools.startsWith(entry.output, TRANSFER_HAXE_DIRECTORY)
				|| !StringTools.endsWith(entry.output, ".hx")) {
				continue;
			}
			var className = entry.output.substring(TRANSFER_HAXE_DIRECTORY.length, entry.output.length - ".hx".length);
			if (TRANSFER_CLASS.match(className)) {
				transferredClasses.set(className, true);
			}
		}
		return [
			for (entry in outputs)
				if (StringTools.startsWith(entry.output, MIGRATION_DIRECTORY)
					&& StringTools.startsWith(entry.source, TRANSFER_MIGRATION_SOURCE_PREFIX)
					&& transferredClasses.exists(entry.source.substr(TRANSFER_MIGRATION_SOURCE_PREFIX.length))) entry
		];
	}

	/**
		Why `value` is not a safe relative path, or null. The checks and their
		order are those of `safe_relative_path` in `common.rb` with
		`dotted_names: true`: surrounding white space and trailing slashes are
		ignored for the check only.
	**/
	public static function relativePathProblem(value:String):Null<String> {
		if (value.indexOf(String.fromCharCode(0)) != -1) {
			return "must be a safe relative path";
		}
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
			|| normalized.split("/").contains("..")) {
			return "must be a safe relative path";
		}
		return normalized.split("/").contains(".") ? "must not contain empty, '.', or '..' segments" : null;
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
