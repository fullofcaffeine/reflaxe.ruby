import reflaxe.ruby.rails.RailsOwnershipManifest;

/** A case of `test/rails_output_ownership/manifest_contract.json`, read field by field. **/
private typedef ManifestCase = {
	final name:String;
	final bytes:haxe.io.Bytes;
	final message:Null<String>;
	final outputs:Null<Array<String>>;
	final transferred:Null<Array<String>>;
}

/**
	Runs the shared manifest cases against the compiler reader, and the
	transferred-migration cases against `transferredMigrations`.

	`test/rails_output_ownership/manifest_contract.json` is the one contract of
	`.railshx/manifest.json`. `test/generators/common_test.rb` runs the same
	cases against the Ruby reader, so a rule that only one side checks fails
	one of the two tests. Run from the repository root:
	`haxe -cp src -cp test -main RailsOwnershipManifestTestMain --interp`.
**/
class RailsOwnershipManifestTestMain {
	static inline final CASES = "test/rails_output_ownership/manifest_contract.json";

	static function main():Void {
		var valid = cases("valid");
		var invalid = cases("invalid");
		for (item in valid) {
			switch (RailsOwnershipManifest.parse(item.bytes, CASES)) {
				case Valid(outputs):
					var actual = [for (entry in outputs) entry.output].join(",");
					var expected = item.outputs == null ? "" : item.outputs.join(",");
					if (actual != expected) {
						throw item.name + ": expected outputs [" + expected + "], got [" + actual + "]";
					}
				case Invalid(message):
					throw item.name + ": a valid manifest was rejected: " + message;
			}
		}
		for (item in invalid) {
			switch (RailsOwnershipManifest.parse(item.bytes, CASES)) {
				case Valid(_):
					throw item.name + ": an invalid manifest was accepted";
				case Invalid(message):
					if (item.message == null || message.indexOf(item.message) == -1) {
						throw item.name + ": expected a message with \"" + item.message + "\", got \"" + message + "\"";
					}
			}
		}
		var transfers = cases("transferredMigrations");
		for (item in transfers) {
			switch (RailsOwnershipManifest.parse(item.bytes, CASES)) {
				case Valid(outputs):
					var actual = [
						for (entry in RailsOwnershipManifest.transferredMigrations(outputs))
							entry.output
					].join(",");
					var expected = item.transferred == null ? "" : item.transferred.join(",");
					if (actual != expected) {
						throw item.name + ": expected transferred migrations [" + expected + "], got [" + actual + "]";
					}
				case Invalid(message):
					throw item.name + ": a transfer case was rejected: " + message;
			}
		}
		Sys.println("[rails-ownership-manifest] "
			+ valid.length
			+ " valid, "
			+ invalid.length
			+ " invalid, and "
			+ transfers.length
			+ " transferred-migration manifest cases match the shared contract");
	}

	/**
		The cases of one group. The case file is test data, so `Dynamic` stays
		in this function: each field is checked and copied into `ManifestCase`.
	**/
	static function cases(group:String):Array<ManifestCase> {
		var data:Dynamic = haxe.Json.parse(sys.io.File.getContent(CASES));
		var list:Array<Dynamic> = Reflect.field(data, group);
		return [
			for (item in list) {
				var text:Dynamic = Reflect.field(item, "text");
				var bytesHex:Dynamic = Reflect.field(item, "bytesHex");
				var outputs:Dynamic = Reflect.field(item, "outputs");
				var message:Dynamic = Reflect.field(item, "message");
				var transferred:Dynamic = Reflect.field(item, "transferred");
				{
					name: Std.string(Reflect.field(item, "name")),
					bytes: if (Std.isOfType(bytesHex, String)) {
						haxe.io.Bytes.ofHex(bytesHex);
					} else {
						haxe.io.Bytes.ofString(Std.isOfType(text, String) ? text : haxe.Json.stringify(Reflect.field(item, "manifest")));
					},
					message: Std.isOfType(message, String) ? message : null,
					outputs: Std.isOfType(outputs, Array) ? [for (output in (outputs : Array<Dynamic>)) Std.string(output)] : null,
					transferred: Std.isOfType(transferred, Array) ? [for (output in (transferred : Array<Dynamic>)) Std.string(output)] : null
				};
			}
		];
	}
}
