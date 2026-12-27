class Cat extends Feline {
	override public function sound():String {
		return "purr, " + super.sound();
	}
}
