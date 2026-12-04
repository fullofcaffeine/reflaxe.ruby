package services;

// A support class with only static inline functions.
//
// Rails mode normally emits no Ruby file for such a class: every call is
// inlined, so nothing names the constant. `Main` takes `StockUnits.fromDozens` as
// a function value, which reaches Ruby as `Services::StockUnits.method(:from_dozens)`.
// The compiler sees that use and emits this class like any other.
class StockUnits {
	public static inline function fromDozens(dozens:Int):Int {
		return dozens * 12;
	}
}
