// Ruby example: a library and a command-line tool with no Rails.
//
// Demonstrates: a multi-file typed domain library, filesystem input, JSON
// output, Ruby-native process behavior, and a callable API for handwritten Ruby.
// Mistake prevented: a call to the library API with the wrong argument type.
// In plain Ruby (general knowledge): the wrong value is accepted and fails
// somewhere inside the method.
// Try it: change `ReportCli.execute(Sys.args())` to
// `ReportCli.execute("README.md")` -> String should be Array<String>
// Negative fixture: `test/fixtures/rubyhx_cli/invalid`, compiled by
// `scripts/ci/rubyhx-cli-smoke.js`.
// Type safety: report fields, analyzer inputs, and JSON encoding are checked in
// Haxe; no Dynamic, Any, Reflect, cast, or raw Ruby escape crosses the app API.
// IntelliSense: editors expose TextAnalyzer, TextReport, TextReportJson, and the
// explicit ReportCli result contract.
// Ruby output: ordinary classes plus File, JSON, Kernel.warn, and Kernel.exit.
class Main {
	static function main():Void {
		ReportCli.execute(Sys.args());
	}
}
