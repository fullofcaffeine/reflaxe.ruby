// CycA and CycB use each other. Haxe initializes CycB first, and CycB then sees CycA.k before it has a value.
class CycA {
	public static var x:Int = Journal.note("CycA.x", CycB.y + 1);
	public static var k:Int = 5;
}
