class Fancy extends Plain {
	public static function make():Plain
		return new Fancy();

	override public function label():String
		return "fancy" + new Zoo().name();
}
