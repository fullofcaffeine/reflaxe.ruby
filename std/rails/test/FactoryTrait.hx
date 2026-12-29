package rails.test;

import ruby.Symbol;

/**
	A Ruby-owned FactoryBot trait tied to one model. Haxe checks the model
	at the call site. FactoryBot checks that the trait exists when the test runs.
**/
abstract FactoryTrait<Model>(Symbol) {
	inline function new(name:Symbol) {
		this = name;
	}

	public static extern inline function of<T>(model:Class<T>, name:String):FactoryTrait<T> {
		return new FactoryTrait<T>(Symbol.of(name));
	}
}
