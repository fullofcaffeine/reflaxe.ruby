/** Keyword override and `super` forwarding both inherit the base ABI. **/
class KeywordChild extends KeywordBase {
	public function new() {
		super();
	}

	override public function configure(options:CallableOptions):String {
		return "child:" + super.configure(options);
	}

	/**
		`super.configure` from another method cannot be Ruby `super`. The generated
		`KeywordBase.instance_method(:configure).bind_call(self, ...)` passes the
		same keywords and skips the override above.
	**/
	public function describe(options:CallableOptions):String {
		return "described:" + super.configure(options);
	}
}
