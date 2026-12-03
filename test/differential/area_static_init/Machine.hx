// A static initializer names a private enum of its own module. The enum file reopens `class Machine`, and Machine has a superclass, so the enum file
// cannot load before the class line: the class body requires it. For bead haxe_ruby-jlqg.47.
private enum State {
	Idle;
	Running(speed:Int);
}

class Machine extends ZBase {
	public static var initial = State.Idle;
	public static var states:Array<State> = [State.Idle, State.Running(3)];

	public static function describe():String {
		return Std.string(initial) + " " + Std.string(states[1]) + " " + states.length;
	}
}
