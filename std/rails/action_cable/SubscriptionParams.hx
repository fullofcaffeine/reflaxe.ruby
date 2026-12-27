package rails.action_cable;

/**
	The params of one subscription, as the browser sends them.

	`ChannelRef` uses this class. App code writes the Haxe names.
**/
@:noCompletion
class SubscriptionParams {
	/** A copy of `params` in which each key has its Ruby name. `test:action-cable` compares the rule with `RubyNaming.toSnakeCase`. **/
	public static function withRailsKeys<TParams>(params:TParams):TParams {
		if (params == null) {
			return params;
		}
		var renamed:TParams = ParamsObject.create(ParamsObject.getPrototypeOf(params));
		for (key in ParamsObject.keys(params)) {
			ParamsObject.defineProperty(renamed, railsKey(key), ParamsObject.getOwnPropertyDescriptor(params, key));
		}
		return renamed;
	}

	static function railsKey(name:String):String {
		return ~/([A-Z])([A-Z][a-z])/g.replace(~/([a-z0-9])([A-Z])/g.replace(name, "$1_$2"), "$1_$2").toLowerCase();
	}
}

/** The functions of the JavaScript `Object` that copy a property without reading its value. **/
@:native("Object")
private extern class ParamsObject {
	static function create<TParams>(prototype:ParamsPrototype<TParams>):TParams;
	static function getPrototypeOf<TParams>(params:TParams):ParamsPrototype<TParams>;
	static function keys<TParams>(params:TParams):Array<String>;
	static function getOwnPropertyDescriptor<TParams>(params:TParams, key:String):ParamsProperty;
	static function defineProperty<TParams>(params:TParams, key:String, property:ParamsProperty):TParams;
}

private extern class ParamsPrototype<TParams> {}
private extern class ParamsProperty {}
