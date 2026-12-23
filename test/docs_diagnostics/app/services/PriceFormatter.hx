package services;

@:native("PriceFormatter")
extern class PriceFormatter {
	public static function call(cents:Int):String;
}
