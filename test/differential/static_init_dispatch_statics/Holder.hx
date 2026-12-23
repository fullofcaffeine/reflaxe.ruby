class Holder {
	public static function one():Labelled
		return Impl.make();

	public static function two():Plain
		return Fancy.make();
}
