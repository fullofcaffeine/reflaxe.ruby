// Negative fixture: Rails output must not refer to compiler source.
//
// A `reflaxe_runtime` build can type `reflaxe.ruby.naming.RubyNaming`, but the
// class is part of the compiler and Rails mode never writes it. The call below
// would reach Ruby as `Reflaxe::Ruby::Naming::RubyNaming.to_local_name(...)`
// and fail at runtime, so the compile must fail instead.
class InvalidCompilerTypeMain {
	static function main():Void {
		Sys.println(reflaxe.ruby.naming.RubyNaming.toLocalName("sampleUserId"));
	}
}
