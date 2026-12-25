package reflaxe.ruby.rails;

#if (macro || reflaxe_runtime)
import rails.macros.RailsDiagnosticCodes;
import haxe.io.Path;
import reflaxe.ruby.rails.RailsOwnershipManifest;
import haxe.macro.Context;
import haxe.macro.Expr.Position;
import reflaxe.output.OutputManager;
import sys.FileSystem;
import sys.io.File;

/**
	One file that the current compile will write, relative to the output root.

	`content` must be the exact text that reaches the disk, because the
	manifest checksum is taken from it and `hxruby:check`/`hxruby:clean`
	compare that checksum with the file bytes.
**/
typedef RailsPlannedOutput = {
	final output:String;
	final content:String;
	final pos:Position;
	final kind:String;
	final source:String;

	/** The SHA-256 of `content`, once something needed it. The manifest and the source map both do. **/
	var ?sha256:String;
}

private typedef OwnershipManifest = {
	version:Int,
	outputs:Array<RailsOwnershipManifestOutput>
}

/** Only the fields of Reflaxe's `_GeneratedFiles.json` that ownership reads. **/
private typedef ReflaxeGeneratedFiles = {
	filesGenerated:Array<String>,
	wasCached:Bool
}

/**
	What `_GeneratedFiles.json` says about the previous compile. `complete` is
	false when there is no readable list, and when an old compile-server build
	listed only the files that it compiled again.
**/
private typedef PreviousFiles = {
	listed:Map<String, Bool>,
	complete:Bool
}

/**
	The single ownership boundary for every file a compile writes.

	RailsHx writes into a Rails application tree, so the compiler must tell its
	own previous output from Rails-owned source. `RubyCompiler` gives this
	module the complete write plan (class files and extra files) after
	compilation and before Reflaxe writes anything. For each planned path that
	already exists, one of these signals must prove RailsHx ownership:

	- `.railshx/manifest.json` from the previous run lists the path;
	- the file starts with a RailsHx generated header (Ruby or ERB comment);
	- Reflaxe's `_GeneratedFiles.json` from the previous compile lists the path
	  (Reflaxe already deletes such files when they become stale, so they are
	  compiler output by definition; this also keeps output from older RailsHx
	  versions, which had no ERB header and a routes-only manifest, writable).

	Any other existing file is Rails-owned: the compile fails before the first
	write. `-D railshx_force_output_ownership` is the only bypass. It is the
	compiler counterpart of the generators' `--force`.

	For a Rails-owned file under `db/migrate/` the force define is deprecated.
	Such a migration has already run in deployed databases, and a Boolean flag
	does not prove which bytes a person reviewed; the reviewed path is the
	digest-bound `hxruby:adopt --migrations --transfer`
	(docs/railshx-migration-adoption-authority.md). The define still replaces
	the file, as in earlier 1.x releases, but reports `RHX2020` as a warning.
	`-D reflaxe_ruby_strict_migration_ownership` makes it the `RHX2020` error.
	While a transfer is unfinished, `.railshx/migration-transfer/` exists and
	every compile stops before the first write: the Haxe source, the
	migration, and the manifest can disagree until its recovery runs.

	After a transfer, the migration is RailsHx output, but it is history that
	databases have already run. `enforceTransferredMigrations` writes it only
	with the bytes whose SHA-256 the manifest records, and stops the compile
	(`RHX2025`) when the generated Ruby or the file differs, or when the
	compile no longer emits it (Reflaxe would delete it as stale output). The
	repair is digest-bound, like the transfer itself:
	`-D railshx_rewrite_transferred_migration=<sha256>` accepts the one new
	digest that the diagnostic reports. Haxe-authored migrations that were
	never transferred keep the ordinary rewrite rule.

	Ownership is not containment, so `enforceContainment` runs first and the
	force define does not bypass it. Reflaxe writes and deletes with calls that
	follow symbolic links. A link at an emitted path, or at one of its parent
	directories, would send the write outside the output root, and a generated
	header in the link target would even prove "ownership". The check is the
	compiler counterpart of `assert_canonical_inside_root!` in
	`lib/hxruby/generators/common.rb`. Pure Ruby output uses the same check.

	Pure Ruby output (no `-D reflaxe_ruby_rails`) has the same ownership check
	with other evidence, because it has no `.railshx/manifest.json`. Every
	release wrote the generated header in each class file, `run.rb`, and the
	loader, and wrote `_GeneratedFiles.json`; only the copied runtime files
	have no header, and `RUNTIME_MARKERS` recognizes those. So output of an
	older release, with or without the list, is still ours. A file without
	such a sign was written or changed by a person or another tool:

	- the last list is complete and does not name the file, or nothing in the
	  output shows an earlier compile: the file is certainly not ours, and the
	  compile stops with `RHX2038`;
	- the list names the file (a generated file was replaced or its header was
	  removed), or the list is missing while other generated files exist: this
	  is not certain, so 1.x prints `RHX2038` as a warning and replaces the
	  file. `-D reflaxe_ruby_strict_output_ownership` makes it the error.

	A file with the bytes that the compile would write is never reported.
	`keepReplacedStaleFiles` protects the other end: a Ruby file that a person
	put in place of the output of a removed class is kept, not deleted.

	The module also renders the next manifest, which records every planned
	output. Entries from the generator lanes are kept. Compiler entries that the
	current compile no longer emits are dropped, so a removed Haxe class does
	not leave a manifest entry for a file that Reflaxe deletes.
**/
class RailsOutputOwnership {
	public static inline final FORCE_DEFINE = "railshx_force_output_ownership";
	public static inline final MANIFEST_PATH = ".railshx/manifest.json";
	public static inline final REFLAXE_GENERATED_LIST = "_GeneratedFiles.json";

	/** Working directory of an unfinished migration ownership transfer (`lib/hxruby/generators/common.rb`). **/
	public static inline final MIGRATION_TRANSFER_PATH = ".railshx/migration-transfer";

	/** Makes the uncertain `RHX2038` cases of pure Ruby output an error. **/
	public static inline final STRICT_OUTPUT_OWNERSHIP_DEFINE = "reflaxe_ruby_strict_output_ownership";

	static inline final OWNERSHIP_DOC = "docs/railshx-generated-artifact-ownership.md";

	/**
		Text that every released version of a copied runtime file contains. The
		copies have no generated header, except in a rooted output.
	**/
	static final RUNTIME_MARKERS = [
		"hxruby/core.rb" => "module HXRuby",
		"hxruby/data_define.rb" => "class Data; end unless defined?(Data)",
		"hxruby/hx_exception.rb" => "class HxException",
		"hxruby/maps.rb" => "module HXRuby",
		"hxruby/source_map.json" => "{\"version\":",
		"hxruby/source_map.rb" => "class SourceMap"
	];

	static inline final MIGRATION_DIRECTORY = RailsOwnershipManifest.MIGRATION_DIRECTORY;

	/** Makes the deprecated force replacement of a Rails-owned migration an error. **/
	public static inline final STRICT_MIGRATION_OWNERSHIP_DEFINE = "reflaxe_ruby_strict_migration_ownership";

	/**
		Accepts reviewed new bytes for a transferred migration. The value is the
		SHA-256 of the new generated Ruby (several are separated by commas), so
		the acceptance covers only the bytes that the `RHX2025` error reported.
	**/
	public static inline final REWRITE_TRANSFERRED_MIGRATION_DEFINE = "railshx_rewrite_transferred_migration";

	static inline final AUTHORITY_DOC = "docs/railshx-migration-adoption-authority.md#compiler-drift";
	static final SHA256 = ~/^[0-9a-f]{64}$/;

	/** Manifest `source` for compiler outputs that have no narrower Rails metadata source. **/
	public static inline final COMPILER_SOURCE = RailsOwnershipManifest.COMPILER_SOURCE;

	static inline final ERB_HEADER_PREFIX = "<%# Generated by RailsHx";
	static final RUBY_HEADER_PREFIXES = ["# Generated by RailsHx", "# Generated by reflaxe.ruby"];

	/**
		The first line of every emitted ERB file. It must stay alone on its line:
		Rails' ERB handler (Erubi with trim) then removes the comment and its
		newline, so the header adds no bytes to the rendered response.
	**/
	public static function erbHeader(metadata:String, source:String):String {
		return ERB_HEADER_PREFIX
			+ " from "
			+ metadata
			+ " "
			+ source
			+ ". Do not edit directly unless you intend to take RailsHx ownership. %>\n";
	}

	/** Manifest `kind` for a compiler output that was not given a more specific kind. **/
	public static function kindForPath(output:String):String {
		if (StringTools.endsWith(output, ".erb")) {
			return "rails_template";
		}
		if (StringTools.startsWith(output, "db/migrate/")) {
			return "rails_migration";
		}
		if (StringTools.startsWith(output, "test/") || StringTools.startsWith(output, "spec/")) {
			return "rails_test";
		}
		if (StringTools.startsWith(output, "config/")) {
			return "rails_config";
		}
		return StringTools.endsWith(output, ".rb") ? "ruby_source" : "file";
	}

	/**
		Checks the whole write plan and returns the next manifest text.

		Every refused path is reported at the position of its Haxe source, then
		the compile stops. Nothing has been written at that point. Pure Ruby
		output (`rails` is false) has no manifest, so the result is null.
	**/
	public static function enforce(outputRoot:String, planned:Array<RailsPlannedOutput>, force:Bool, fallbackPos:Position, rails:Bool):Null<String> {
		// Before the manifest is read: the manifest is itself a written path.
		enforceContainment(outputRoot, planned, fallbackPos, rails ? [MANIFEST_PATH] : []);
		if (rails) {
			enforceNoPendingMigrationTransfer(outputRoot, fallbackPos);
		}
		var previous = rails ? readManifest(outputRoot, fallbackPos) : [];
		var manifestOwned = new Map<String, Bool>();
		for (entry in previous) {
			manifestOwned.set(entry.output, true);
		}
		var previouslyGenerated = readReflaxeGeneratedFiles(outputRoot);

		// `RubyOutputLayout` stops a build with two writers for one path. The map
		// still guarantees that the manifest records each path once.
		var byOutput = new Map<String, RailsPlannedOutput>();
		for (entry in planned) {
			if (entry.output != MANIFEST_PATH) {
				byOutput.set(entry.output, entry);
			}
		}
		var outputs = [for (entry in byOutput) entry];
		outputs.sort((a, b) -> compareStrings(a.output, b.output));

		var refused = 0;
		for (entry in outputs) {
			var fullPath = Path.normalize(Path.join([outputRoot, entry.output]));
			if (!FileSystem.exists(fullPath) || manifestOwned.exists(entry.output)) {
				continue;
			}
			var listed = isListed(previouslyGenerated, outputRoot, entry.output);
			if ((rails && listed) || hasGeneratedHeader(fullPath)) {
				continue;
			}
			if (!rails && (hasCompilerSign(fullPath, entry.output) || holdsText(fullPath, entry.content))) {
				continue;
			}
			var migration = rails && StringTools.startsWith(entry.output, MIGRATION_DIRECTORY);
			if (force && !migration) {
				Context.warning((rails ? "RailsHx takes ownership of existing Rails artifact " : "reflaxe.ruby takes ownership of existing file ")
					+ entry.output
					+ " because -D "
					+ FORCE_DEFINE
					+ " is set; its previous content is replaced.",
					entry.pos);
				continue;
			}
			if (!rails) {
				var certain = !listed && (previouslyGenerated.complete || !hasEarlierOutput(outputRoot, outputs));
				if (reportPlainFile(outputRoot, entry, listed, certain, previouslyGenerated.complete)) {
					refused++;
				}
				continue;
			}
			if (force && !Context.defined(STRICT_MIGRATION_OWNERSHIP_DEFINE)) {
				// Earlier 1.x releases replaced the migration here, so a build
				// that relies on it keeps compiling. The warning names the
				// reviewed path and the define that makes this an error.
				Context.warning(RailsDiagnosticCodes.tag(RailsDiagnosticCodes.OUTPUT_OWNERSHIP_REFUSED)
					+ "RailsHx replaces Rails-owned migration "
					+ entry.output
					+ " because -D "
					+ FORCE_DEFINE
					+
					" is set. This is deprecated: the migration has already run in deployed databases, and the define does not prove which bytes were reviewed. "
					+ migrationOwnershipAdvice(entry.output)
					+ " Define "
					+ STRICT_MIGRATION_OWNERSHIP_DEFINE
					+ " to make this an error.",
					entry.pos);
				continue;
			}
			refused++;
			if (migration) {
				Context.reportError(RailsDiagnosticCodes.tag(RailsDiagnosticCodes.OUTPUT_OWNERSHIP_REFUSED)
					+ "RailsHx refuses to overwrite Rails-owned migration "
					+ entry.output
					+ ". The file exists, is not listed in "
					+ MANIFEST_PATH
					+ ", and has no RailsHx generated header."
					+ (force ? " -D " + STRICT_MIGRATION_OWNERSHIP_DEFINE + " stops -D " + FORCE_DEFINE + " from replacing it." : "")
					+ " Rename or remove the Haxe migration that emits this path, or "
					+ migrationOwnershipAdvice(entry.output),
					entry.pos);
				continue;
			}
			Context.reportError(RailsDiagnosticCodes.tag(RailsDiagnosticCodes.OUTPUT_OWNERSHIP_REFUSED)
				+ "RailsHx refuses to overwrite non-owned Rails artifact "
				+ entry.output
				+ ". The file exists, is not listed in "
				+ MANIFEST_PATH
				+
				", and has no RailsHx generated header. Keep it Rails-owned and remove or rename the Haxe source that emits this path, or move/delete the file. To replace it and take RailsHx ownership, compile once with -D "
				+ FORCE_DEFINE
				+ " (see docs/railshx-generated-artifact-ownership.md).",
				entry.pos);
		}
		if (!rails) {
			if (refused > 0) {
				Context.fatalError(RailsDiagnosticCodes.tag(RailsDiagnosticCodes.OUTPUT_OWNERSHIP_CHECK_FAILED)
					+ "reflaxe.ruby output ownership check failed for "
					+ refused
					+ " file(s); no output was written.",
					fallbackPos);
			}
			return null;
		}
		var transferred = new Map<String, RailsOwnershipManifestOutput>();
		for (entry in RailsOwnershipManifest.transferredMigrations(previous)) {
			transferred.set(entry.output, entry);
		}
		refused += enforceTransferredMigrations(outputRoot, outputs, transferred, fallbackPos);
		if (refused > 0) {
			Context.fatalError(RailsDiagnosticCodes.tag(RailsDiagnosticCodes.OUTPUT_OWNERSHIP_CHECK_FAILED)
				+ "RailsHx output ownership check failed for "
				+ refused
				+ " file(s); no output was written.",
				fallbackPos);
		}

		return renderManifest(previous, outputs, transferred);
	}

	/**
		Reports a file at an emitted path of pure Ruby output that has no sign
		of the compiler. `certain` decides between the error and the 1.x
		warning (see the class comment). Returns true when it is an error.
	**/
	static function reportPlainFile(outputRoot:String, entry:RailsPlannedOutput, listed:Bool, certain:Bool, hasList:Bool):Bool {
		var refuse = certain || Context.defined(STRICT_OUTPUT_OWNERSHIP_DEFINE);
		var reason = if (listed) {
			"An earlier compile wrote this path, but the file has no generated header now, so it was replaced or edited by hand.";
		} else if (certain && !hasList) {
			"The file has no generated header, and " + outputRoot + " has no output of an earlier compile, so the file looks hand-written.";
		} else if (certain) {
			"The file has no generated header, and " + REFLAXE_GENERATED_LIST + " of the last compile does not list it, so the file looks hand-written.";
		} else {
			"The file has no generated header, and there is no complete " + REFLAXE_GENERATED_LIST + " that shows who wrote it.";
		};
		var advice = " To keep the file, move or rename it, change the Haxe source that emits this path, or compile into another directory.";
		var code = RailsDiagnosticCodes.tag(RailsDiagnosticCodes.PLAIN_OUTPUT_OWNERSHIP);
		if (!refuse) {
			Context.warning(code + "reflaxe.ruby replaces " + entry.output + " in " + outputRoot + ". " + reason + " This is deprecated." + advice
				+ " Define " + STRICT_OUTPUT_OWNERSHIP_DEFINE + " to make this an error (see " + OWNERSHIP_DOC + ").",
				entry.pos);
			return false;
		}
		Context.reportError(code + "reflaxe.ruby refuses to overwrite " + entry.output + " in " + outputRoot + ". " + reason + advice
			+ " To replace it, compile once with -D " + FORCE_DEFINE + " (see " + OWNERSHIP_DOC + ").",
			entry.pos);
		return true;
	}

	/** True when a file of this write plan shows that a compile wrote to the output root before. **/
	static function hasEarlierOutput(outputRoot:String, outputs:Array<RailsPlannedOutput>):Bool {
		for (entry in outputs) {
			var path = Path.join([outputRoot, entry.output]);
			if (FileSystem.exists(path) && hasCompilerSign(path, entry.output)) {
				return true;
			}
		}
		return false;
	}

	/**
		Keeps a Ruby file that a person put in place of generated output.

		Reflaxe deletes each file that its last list names and this compile does
		not write. To move a class from Haxe to Ruby, a person removes the Haxe
		class and writes Ruby at the same path; the next compile then deleted
		that Ruby file. Generated Ruby always has a sign of the compiler, so a
		listed `.rb` file without one is taken off the list that Reflaxe
		deletes, with a warning. The next compile does not list it, so it
		belongs to the application from then on. Other file types are left
		alone: old releases wrote ERB without a header.

		`outputMetadata` is private in Reflaxe; `@:privateAccess` keeps the
		vendored copy unpatched.
	**/
	public static function keepReplacedStaleFiles(manager:OutputManager, outputRoot:String, planned:Array<RailsPlannedOutput>, pos:Position):Void {
		var metadata = @:privateAccess manager.outputMetadata;
		if (metadata == null || !Std.isOfType(metadata.filesGenerated, Array)) {
			return;
		}
		var current = new Map<String, Bool>();
		for (entry in planned) {
			current.set(entry.output, true);
			current.set(recordedPath(outputRoot, entry.output), true);
		}
		for (file in metadata.filesGenerated.copy()) {
			if (current.exists(file) || !StringTools.endsWith(file, ".rb")) {
				continue;
			}
			var path = Path.join([outputRoot, file]);
			if (!FileSystem.exists(path) || FileSystem.isDirectory(path) || hasCompilerSign(path, file)) {
				continue;
			}
			metadata.filesGenerated.remove(file);
			Context.warning(RailsDiagnosticCodes.tag(RailsDiagnosticCodes.REPLACED_STALE_OUTPUT_KEPT)
				+ "reflaxe.ruby keeps "
				+ file
				+ " in "
				+ outputRoot
				+
				". An earlier compile wrote this path and this one does not, but the file has no generated header now, so it looks hand-written. It is your file from now on; delete it if you do not need it (see "
				+ OWNERSHIP_DOC
				+ ").",
				pos);
		}
	}

	/**
		Stops a compile that would change or delete a transferred migration,
		and returns the number of refused paths. Nothing has been written yet.

		A transfer moved the reviewed bytes of a Rails migration that databases
		have already run, and the manifest records their SHA-256. RailsHx must
		never change that history silently
		(docs/railshx-migration-adoption-authority.md), so the compile writes a
		transferred migration only when the generated Ruby has the recorded
		digest and the file still has it, or is missing and gets it back.

		It refuses (`RHX2025`):

		- generated Ruby with another digest, because the Haxe source changed
		  or because only the compiler did;
		- a file that no longer has the recorded digest: it was edited after
		  the transfer, and the compile would replace the edit;
		- a transferred migration that this compile does not emit: Reflaxe
		  deletes a stale file that its previous `_GeneratedFiles.json` lists,
		  and the manifest entry would be dropped.

		The force define does not reach this check. The only bypass is
		`-D railshx_rewrite_transferred_migration=<sha256>`: it accepts the
		write of generated Ruby with exactly that digest, which the manifest
		then records. A digest that no transferred migration needs gets a
		warning, so the define does not stay in a build file unnoticed. The
		define proves nothing about the new bytes; when only the generated
		Ruby changed, the error names `hxruby:adopt --migrations
		--review-rewrite`, which compares their operations with the recorded
		ones before it prints the define.
	**/
	static function enforceTransferredMigrations(outputRoot:String, outputs:Array<RailsPlannedOutput>, transferred:Map<String, RailsOwnershipManifestOutput>,
			fallbackPos:Position):Int {
		var accepted = acceptedMigrationRewrites(fallbackPos);
		var used = new Map<String, Bool>();
		var emitted = new Map<String, Bool>();
		var refused = 0;
		for (entry in outputs) {
			var record = transferred.get(entry.output);
			if (record == null) {
				continue;
			}
			emitted.set(entry.output, true);
			var generated = Sha256Hex.sha256Hex(haxe.io.Bytes.ofString(entry.content));
			var fullPath = Path.normalize(Path.join([outputRoot, entry.output]));
			var onDiskBytes = FileSystem.exists(fullPath) ? File.getBytes(fullPath) : null;
			var onDisk:Null<String> = onDiskBytes == null ? null : onDiskBytes.toString();
			var onDiskSha256:Null<String> = onDiskBytes == null ? null : Sha256Hex.sha256Hex(onDiskBytes);
			if (generated == record.sha256 && (onDiskSha256 == null || onDiskSha256 == record.sha256)) {
				continue;
			}
			if (accepted.exists(generated)) {
				used.set(generated, true);
				Context.warning(RailsDiagnosticCodes.tag(RailsDiagnosticCodes.TRANSFERRED_MIGRATION_DRIFT)
					+ "RailsHx rewrites transferred migration "
					+ entry.output
					+ " with generated Ruby sha256 "
					+ generated
					+ ", because -D "
					+ REWRITE_TRANSFERRED_MIGRATION_DEFINE
					+ " accepts that digest; "
					+ MANIFEST_PATH
					+ " records it from now on. Review the change of the file before you commit it, then remove the define.",
					entry.pos);
				continue;
			}
			refused++;
			var causes:Array<String> = [];
			if (generated != record.sha256) {
				causes.push("This compile generates Ruby with sha256 " + generated + ".");
			}
			if (onDiskSha256 != null && onDiskSha256 != record.sha256) {
				causes.push("The file has sha256 " + onDiskSha256 + ": it was edited after RailsHx recorded it.");
			}
			var difference = onDisk == null ? null : firstDifference(onDisk, entry.content);
			// The rewrite review compares new Ruby with the recorded file, so it
			// helps only while the file still holds the recorded bytes.
			var acceptance = " To write the generated bytes after you review them, compile once with -D ";
			if (generated != record.sha256 && onDiskSha256 == record.sha256) {
				acceptance = " To write the generated bytes, first run `bin/rails generate hxruby:adopt --migrations --review-rewrite --from "
					+ entry.output
					+ "`: it compares their operations with the recorded ones and prints the define only when they match."
					+ " Then compile once with -D ";
			}
			Context.reportError(RailsDiagnosticCodes.tag(RailsDiagnosticCodes.TRANSFERRED_MIGRATION_DRIFT)
				+ "RailsHx refuses to change transferred migration "
				+ entry.output
				+ ". "
				+ MANIFEST_PATH
				+ " records its Ruby with sha256 "
				+ record.sha256
				+ ", and databases may already have run that migration. "
				+ causes.join(" ")
				+ (difference == null ? "" : " " + difference)
				+ " Restore the Haxe source and the file to the recorded bytes, and put a schema change in a new migration."
				+ acceptance
				+ REWRITE_TRANSFERRED_MIGRATION_DEFINE
				+ "="
				+ generated
				+ " (see "
				+ AUTHORITY_DOC
				+ ").",
				entry.pos);
		}
		var dropped = [for (output in transferred.keys()) if (!emitted.exists(output)) output];
		dropped.sort(compareStrings);
		var previouslyGenerated = dropped.length == 0 ? {listed: new Map<String, Bool>(), complete: false} : readReflaxeGeneratedFiles(outputRoot);
		for (output in dropped) {
			refused++;
			// The recorded source is `@:railsMigration migrations.<Class>`.
			var haxeClass = transferred.get(output).source.substr("@:railsMigration ".length);
			Context.reportError(RailsDiagnosticCodes.tag(RailsDiagnosticCodes.TRANSFERRED_MIGRATION_DRIFT)
				+ "This compile does not emit transferred migration "
				+ output
				+ ": its Haxe class "
				+ haxeClass
				+ " is not part of the build, so the compile would drop the migration from "
				+ MANIFEST_PATH
				+ (isListed(previouslyGenerated, outputRoot, output) ? ", and Reflaxe would delete the file as stale output" : "")
				+ ". Add `import "
				+ haxeClass
				+ ";` to the main class. To retire the migration on purpose, remove its two "
				+ MANIFEST_PATH
				+ " entries in a reviewed change (see "
				+ AUTHORITY_DOC
				+ ").",
				fallbackPos);
		}
		var unused = [for (digest in accepted.keys()) if (!used.exists(digest)) digest];
		unused.sort(compareStrings);
		for (digest in unused) {
			Context.warning(RailsDiagnosticCodes.tag(RailsDiagnosticCodes.TRANSFERRED_MIGRATION_DRIFT)
				+ "-D "
				+ REWRITE_TRANSFERRED_MIGRATION_DEFINE
				+ " lists sha256 "
				+ digest
				+ ", but no transferred migration of this compile needs it. Remove it from the build.",
				fallbackPos);
		}
		return refused;
	}

	/**
		The digests that `-D railshx_rewrite_transferred_migration` accepts.
		A value that is not a list of SHA-256 digests stops the compile: a
		Boolean define would accept bytes that nobody reviewed.
	**/
	static function acceptedMigrationRewrites(pos:Position):Map<String, Bool> {
		var accepted = new Map<String, Bool>();
		if (!Context.defined(REWRITE_TRANSFERRED_MIGRATION_DEFINE)) {
			return accepted;
		}
		var value = Context.definedValue(REWRITE_TRANSFERRED_MIGRATION_DEFINE);
		for (part in (value == null ? "" : value).split(",")) {
			var digest = StringTools.trim(part);
			if (!SHA256.match(digest)) {
				Context.fatalError(RailsDiagnosticCodes.tag(RailsDiagnosticCodes.TRANSFERRED_MIGRATION_DRIFT)
					+ "-D "
					+ REWRITE_TRANSFERRED_MIGRATION_DEFINE
					+
					" needs the sha256 of the new generated Ruby that the RHX2025 error reports (64 lowercase hex digits; separate several with commas), not `"
					+ value
					+ "`. No output was written.",
					pos);
			}
			accepted.set(digest, true);
		}
		return accepted;
	}

	/**
		Names the first line where `next` differs from `current`, so the
		diagnostic shows what the compile would change. Null when equal.
	**/
	static function firstDifference(current:String, next:String):Null<String> {
		var currentLines = current.split("\n");
		var nextLines = next.split("\n");
		var count = currentLines.length > nextLines.length ? currentLines.length : nextLines.length;
		for (index in 0...count) {
			var before = index < currentLines.length ? currentLines[index] : null;
			var after = index < nextLines.length ? nextLines[index] : null;
			if (before != after) {
				return "First difference, line "
					+ (index + 1)
					+ ": the file has "
					+ quoteLine(before)
					+ ", this compile writes "
					+ quoteLine(after)
					+ ".";
			}
		}
		return null;
	}

	static function quoteLine(line:Null<String>):String {
		if (line == null) {
			return "no line";
		}
		var text = StringTools.trim(line);
		return "`" + (text.length > 120 ? text.substr(0, 117) + "..." : text) + "`";
	}

	static function migrationOwnershipAdvice(output:String):String {
		return "move the Rails migration to RailsHx through a reviewed transfer: bin/rails generate hxruby:adopt --migrations --from "
			+ output
			+ " --dry-run, then --transfer with the values of its report (see docs/railshx-migration-adoption-authority.md).";
	}

	/**
		Stops the compile before the first write while a migration ownership
		transfer is unfinished. A compile in that window could record or delete
		files from a state that the transfer recovery then cannot prove.
	**/
	static function enforceNoPendingMigrationTransfer(outputRoot:String, pos:Position):Void {
		var path = Path.normalize(Path.join([outputRoot, MIGRATION_TRANSFER_PATH]));
		if (FileSystem.exists(path)) {
			Context.fatalError(RailsDiagnosticCodes.tag(RailsDiagnosticCodes.OUTPUT_OWNERSHIP_CHECK_FAILED)
				+ "A migration ownership transfer is unfinished ("
				+ MIGRATION_TRANSFER_PATH
				+ " exists), so no output was written. Run `bin/rails generate hxruby:adopt --migrations --recover` first.",
				pos);
		}
	}

	/**
		Stops the compile when a path that this compile writes or deletes does
		not stay inside the output root. Nothing has been written at that point.

		Checked paths: every planned output, `extraPaths`, Reflaxe's
		`_GeneratedFiles.json`, and every path that file lists (Reflaxe deletes
		the listed files that this compile no longer emits).

		Rules, for each path:

		- it must be relative and must not contain `..`;
		- no existing component below the output root may be a symbolic link.
		  This covers the file itself and each parent directory, and also a
		  link that points back inside the root;
		- a dangling link is refused too, because a write through it creates
		  the link target.

		The output root itself may be a symbolic link. It is resolved once, and
		only links inside it matter. A root that does not exist yet has no links
		inside it, so only the lexical rule applies.

		The Haxe macro API has no `lstat`. `FileSystem.fullPath` resolves links,
		so a component is a link when its resolved path is not the resolved
		parent plus its own name.
	**/
	public static function enforceContainment(outputRoot:String, planned:Array<RailsPlannedOutput>, fallbackPos:Position, ?extraPaths:Array<String>):Void {
		var canonicalRoot:Null<String> = null;
		if (FileSystem.exists(outputRoot)) {
			try {
				canonicalRoot = Path.normalize(FileSystem.fullPath(outputRoot));
			} catch (error:haxe.Exception) {
				Context.fatalError("reflaxe.ruby cannot resolve the output root " + outputRoot + ": " + error.message, fallbackPos);
			}
		}

		var checks:Array<{output:String, pos:Position, action:String}> = [];
		var plannedPaths = new Map<String, Bool>();
		for (entry in planned) {
			plannedPaths.set(entry.output, true);
			checks.push({output: entry.output, pos: entry.pos, action: "write"});
		}
		for (path in (extraPaths == null ? [] : extraPaths).concat([REFLAXE_GENERATED_LIST])) {
			if (!plannedPaths.exists(path)) {
				plannedPaths.set(path, true);
				checks.push({output: path, pos: fallbackPos, action: "write"});
			}
		}
		var stale = [
			for (path in readReflaxeGeneratedFiles(outputRoot).listed.keys())
				if (!plannedPaths.exists(path)) path
		];
		stale.sort(compareStrings);
		for (path in stale) {
			checks.push({output: path, pos: fallbackPos, action: "delete the stale output"});
		}

		var resolvedDirectories = new Map<String, String>();
		var refused = 0;
		for (check in checks) {
			var problem = containmentProblem(canonicalRoot, check.output, resolvedDirectories);
			if (problem == null) {
				continue;
			}
			refused++;
			Context.reportError("reflaxe.ruby refuses to "
				+ check.action
				+ " "
				+ check.output
				+ " in "
				+ outputRoot
				+ ": "
				+ problem
				+ ". Generated output must stay inside the output root. Remove the link, or change the Haxe source that emits this path. -D "
				+ FORCE_DEFINE
				+ " does not bypass this check.",
				check.pos);
		}
		if (refused > 0) {
			Context.fatalError("Output containment check failed for " + refused + " path(s); no output was written.", fallbackPos);
		}
	}

	/**
		Returns why `output` does not stay inside the output root, or null.
		`resolvedDirectories` caches the parent directories that passed, keyed
		by the unresolved path, so shared parents are resolved once per compile.
	**/
	static function containmentProblem(canonicalRoot:Null<String>, output:String, resolvedDirectories:Map<String, String>):Null<String> {
		if (output == "" || Path.isAbsolute(output)) {
			return "it is not a path relative to the output root";
		}
		var segments = Path.normalize(output).split("/").filter(segment -> segment != "" && segment != ".");
		if (segments.contains("..")) {
			return "the path leaves the output root through `..`";
		}
		if (canonicalRoot == null) {
			return null;
		}
		var current = canonicalRoot;
		for (index in 0...segments.length) {
			var segment = segments[index];
			var isLeaf = index == segments.length - 1;
			var next = Path.join([current, segment]);
			var known = resolvedDirectories.get(next);
			if (known != null) {
				current = known;
				continue;
			}
			var label = isLeaf ? "the path" : "its parent directory " + segments.slice(0, index + 1).join("/");
			if (!FileSystem.exists(next)) {
				// `exists` follows links, so a dangling link looks absent. The
				// directory listing still shows its name.
				return directoryLists(current, segment) ? "" + label + " is a dangling symbolic link" : null;
			}
			var resolved:String;
			try {
				resolved = Path.normalize(FileSystem.fullPath(next));
			} catch (error:haxe.Exception) {
				return "" + label + " cannot be resolved (" + error.message + ")";
			}
			// A difference in letter case only is the same directory entry on a
			// case-insensitive file system (macOS, Windows), not a link. On a
			// case-sensitive one it can only be a link to a sibling in the same
			// directory, which stays inside the root.
			if (resolved != next && resolved.toLowerCase() != next.toLowerCase()) {
				return "" + label + " is a symbolic link to " + resolved;
			}
			if (!isLeaf) {
				resolvedDirectories.set(next, resolved);
			}
			current = resolved;
		}
		return null;
	}

	static function directoryLists(directory:String, name:String):Bool {
		try {
			var wanted = name.toLowerCase();
			for (entry in FileSystem.readDirectory(directory)) {
				if (entry.toLowerCase() == wanted) {
					return true;
				}
			}
		} catch (_:haxe.Exception) {}
		return false;
	}

	static function renderManifest(previous:Array<RailsOwnershipManifestOutput>, outputs:Array<RailsPlannedOutput>,
			transferred:Map<String, RailsOwnershipManifestOutput>):String {
		var emitted = new Map<String, Bool>();
		for (entry in outputs) {
			emitted.set(entry.output, true);
		}
		// Generator-lane entries stay. A compiler-lane entry stays only when this
		// compile emits the same path again (and is then replaced below).
		var next:Array<RailsOwnershipManifestOutput> = [
			for (entry in previous)
				if (!emitted.exists(entry.output) && !RailsOwnershipManifest.isCompilerSource(entry.source)) entry
		];
		for (entry in outputs) {
			// A transferred migration keeps its recorded kind and source, so
			// the transfer pair stays recognizable when its Haxe class moves.
			var record = transferred.get(entry.output);
			next.push({
				output: entry.output,
				kind: record == null ? entry.kind : record.kind,
				source: record == null ? entry.source : record.source,
				// Hash the UTF-8 bytes that reach the disk. `Sha256.encode` hashes
				// character codes, so one non-ASCII character in a view gave a
				// checksum that `hxruby:check` could not match.
				sha256: entry.sha256 = Sha256Hex.sha256Hex(haxe.io.Bytes.ofString(entry.content))
			});
		}
		next.sort((a, b) -> compareStrings(a.output, b.output));
		var manifest:OwnershipManifest = {
			version: RailsOwnershipManifest.VERSION,
			outputs: next
		};
		return haxe.Json.stringify(manifest, null, "  ") + "\n";
	}

	/**
		Reads the previous manifest. A manifest that cannot prove ownership
		(invalid text, unknown version, an unsafe or repeated path, a bad
		checksum) stops the compile. `RailsOwnershipManifest` holds the rules,
		which are the rules of the Ruby generator reader. A directory at the
		manifest path counts as no manifest, as in Ruby.
	**/
	static function readManifest(outputRoot:String, pos:Position):Array<RailsOwnershipManifestOutput> {
		var manifestPath = Path.normalize(Path.join([outputRoot, MANIFEST_PATH]));
		if (!FileSystem.exists(manifestPath) || FileSystem.isDirectory(manifestPath)) {
			return [];
		}
		var bytes:haxe.io.Bytes;
		try {
			bytes = File.getBytes(manifestPath);
		} catch (error:haxe.Exception) {
			Context.fatalError("Invalid RailsHx manifest " + manifestPath + ": " + error.message, pos);
		}
		return switch (RailsOwnershipManifest.parse(bytes, manifestPath)) {
			case Valid(outputs):
				outputs;
			case Invalid(message):
				Context.fatalError(message, pos);
		}
	}

	/**
		Reflaxe's own list of the files the previous compile wrote. It is only a
		supporting signal, so an absent or unreadable list means "no evidence".
	**/
	static function readReflaxeGeneratedFiles(outputRoot:String):PreviousFiles {
		var listed = new Map<String, Bool>();
		var complete = false;
		var listPath = Path.normalize(Path.join([outputRoot, REFLAXE_GENERATED_LIST]));
		if (!FileSystem.exists(listPath)) {
			return {listed: listed, complete: false};
		}
		try {
			var parsed:Null<ReflaxeGeneratedFiles> = haxe.Json.parse(File.getContent(listPath));
			if (parsed != null && Std.isOfType(parsed.filesGenerated, Array)) {
				for (path in parsed.filesGenerated) {
					if (Std.isOfType(path, String)) {
						listed.set(path, true);
					}
				}
				complete = parsed.wasCached != true;
			}
		} catch (_:haxe.Exception) {}
		return {listed: listed, complete: complete};
	}

	static function isListed(previous:PreviousFiles, outputRoot:String, output:String):Bool {
		return previous.listed.exists(output) || previous.listed.exists(recordedPath(outputRoot, output));
	}

	/**
		The name that Reflaxe's `OutputManager.recordOutputFile` gives an output
		in its list. It removes the text of the output root from the joined
		path, and that join drops a leading `./`: with `ruby_output=./out` the
		list has `out/main.rb`, not `main.rb`.
	**/
	static function recordedPath(outputRoot:String, output:String):String {
		var directory = StringTools.endsWith(outputRoot, "/") ? outputRoot : outputRoot + "/";
		return StringTools.replace(Path.join([outputRoot, output]), directory, "");
	}

	/** True when the first line of the file is a generated header. It reads only that line. **/
	static function hasGeneratedHeader(path:String):Bool {
		if (FileSystem.isDirectory(path)) {
			return false;
		}
		var found = false;
		try {
			var input = File.read(path);
			try {
				var line = input.readLine();
				found = StringTools.startsWith(line, ERB_HEADER_PREFIX) || isRubyHeader(line);
			} catch (_:haxe.Exception) {}
			input.close();
		} catch (_:haxe.Exception) {}
		return found;
	}

	static function isRubyHeader(line:String):Bool {
		for (prefix in RUBY_HEADER_PREFIXES) {
			if (StringTools.startsWith(line, prefix)) {
				return true;
			}
		}
		return false;
	}

	/**
		True when the Ruby file still shows that the compiler wrote it: a
		generated header in the comment block at the top (a formatter can put a
		magic comment above it), or the known text of a copied runtime file.
	**/
	static function hasCompilerSign(path:String, output:String):Bool {
		if (hasGeneratedHeader(path)) {
			return true;
		}
		var text = readText(path);
		if (text == null) {
			return false;
		}
		for (line in text.split("\n")) {
			var trimmed = StringTools.trim(line);
			if (trimmed != "" && !StringTools.startsWith(trimmed, "#")) {
				break;
			}
			if (isRubyHeader(trimmed)) {
				return true;
			}
		}
		for (name => marker in RUNTIME_MARKERS) {
			if ((output == name || StringTools.endsWith(output, "/" + name)) && text.indexOf(marker) != -1) {
				return true;
			}
		}
		return false;
	}

	static function holdsText(path:String, content:String):Bool {
		return readText(path) == content;
	}

	/**
		The text of a file, or null when it cannot be read as UTF-8 text.
		`Bytes.toString` raises an error for invalid UTF-8 that `catch` sees; a
		string operation on such text from `File.getContent` does not.
	**/
	static function readText(path:String):Null<String> {
		try {
			return FileSystem.isDirectory(path) ? null : File.getBytes(path).toString();
		} catch (_:haxe.Exception) {
			return null;
		}
	}

	static function compareStrings(a:String, b:String):Int {
		return a < b ? -1 : (a > b ? 1 : 0);
	}
}
#end
