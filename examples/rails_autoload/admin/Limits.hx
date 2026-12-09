package admin;

// A support class with only static inline functions.
//
// Demonstrates: every call is inlined at the call site, so Rails mode emits no
// Ruby file for this class, and no generated file may require one.
class Limits {
	public static inline function twice(value:Int):Int {
		return value * 2;
	}
}
