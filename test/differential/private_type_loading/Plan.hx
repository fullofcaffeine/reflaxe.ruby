private interface Step {
	function run():String;
}

private class FirstStep implements Plan {
	public function new() {}

	public function run():String {
		return "first step";
	}
}

interface Plan extends Step {}

class PlanUse {
	public static function first():Plan {
		return new FirstStep();
	}
}
