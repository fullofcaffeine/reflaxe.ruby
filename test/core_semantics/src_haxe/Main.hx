/**
	Differential regression fixture for core RubyHx statement and expression
	lowering.

	Each `*Cases` class covers one wrong-code bug that comparing `haxe --interp`
	with the generated Ruby found. `scripts/ci/core-subset-smoke.js` runs this
	program on the Haxe interpreter (the oracle) and as Ruby in both profiles, and
	all three must print `test/core_semantics/expected.stdout`. The snapshot case
	`core_semantics` pins the generated Ruby shape.

	Loop bounds and operands come from runtime values on purpose: Haxe unrolls
	loops and folds expressions over compile-time constants, which would hide the
	lowering under test.
**/
class Main {
	static function main():Void {
		DoWhileCases.run();
		IncrementCases.run();
		LoopSwitchCases.run();
		FunctionFieldCases.run();
		AnonFieldCases.run();
		HygieneCases.run();
		StringConcatCases.run();
		LoopCaptureCases.run();
		EqualityCases.run();
		IndexAndCastCases.run();
	}
}
