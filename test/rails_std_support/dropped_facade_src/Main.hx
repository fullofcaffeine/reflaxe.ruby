import rails.active_storage.SignedId;
import rails.tools.Helper;
import rails.turbo.StreamName;

/**
	Uses of classes under `rails.*`, which Rails mode does not write
	(haxe_ruby-jlqg.46). The first three functions name a Ruby constant that
	nothing defines and get a warning. The others work, and get none.
**/
class Main {
	static function callsHelper():Int {
		return Helper.twice(2);
	}

	static function makesHelper():Int {
		return new Helper().size;
	}

	static function storesFacadeFunction():String {
		var build = StreamName.named;
		return build("todos");
	}

	static function callsFacade():String {
		return StreamName.named("todos");
	}

	static function readsSignedId(value:String):String {
		return SignedId.unchecked(value);
	}

	static function main() {
		Sys.println(callsFacade());
		Sys.println(readsSignedId("signed"));
		if (Sys.args().length > 0) {
			Sys.println(callsHelper() + makesHelper() + storesFacadeFunction());
		}
	}
}
