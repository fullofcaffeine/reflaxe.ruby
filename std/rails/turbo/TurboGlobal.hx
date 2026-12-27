package rails.turbo;

/**
	The object `window.Turbo`, which the `turbo-rails` JavaScript creates.

	It is the only place where `rails.turbo.Turbo` meets the page: the page can
	load without Turbo, so `current` can be null. The two members are variables
	because reading a method of an extern would make Haxe bind it.
**/
@:noCompletion
typedef TurboGlobal = {
	final ?visit:(location:String, options:TurboVisitOptions) -> Void;
	final ?renderStreamMessage:(html:String) -> Void;
}

@:noCompletion
@:native("window")
extern class TurboWindow {
	@:native("Turbo")
	static final current:Null<TurboGlobal>;
}
