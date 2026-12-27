package rails.active_record;

@:autoBuild(rails.macros.ModelMacro.build())
class Base<T> {
	public function new() {}

	@:native("persisted?")
	@:rubyExternStub
	public function persisted():Bool {
		return false;
	}

	@:native("valid?")
	@:rubyExternStub
	public function valid():Bool {
		return false;
	}

	/**
		The text that names this record in the whole app (`to_gid_param`). It needs
		a saved record. Turbo names the stream of a record with it.
	**/
	@:rubyExternStub
	public function toGidParam():String {
		return "";
	}

	@:rubyExternStub
	public function save():Bool {
		return false;
	}
}
