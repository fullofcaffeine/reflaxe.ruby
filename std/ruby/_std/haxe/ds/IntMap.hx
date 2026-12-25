package haxe.ds;

import ruby.NativeHash;
import ruby.NativeHashData;
import ruby.NativeHashEntry;
import ruby.NativeIterator;

/**
	Int map over a Ruby Hash. Each access gives a whole Float key its Integer
	(`NativeHash.intKey`). `set`, `get`, and `exists` use the Hash here and not
	through `NativeHash`, which pays for that test.
**/
class IntMap<T> implements haxe.Constraints.IMap<Int, T> {
	final data:NativeHashData<Int, T>;

	public function new() {
		data = NativeHash.create();
	}

	public function set(key:Int, value:T):Void
		untyped __ruby__("{0}[{1}] = {2}", data, NativeHash.intKey(key), value);

	public function get(key:Int):Null<T>
		return untyped __ruby__("{0}[{1}]", data, NativeHash.intKey(key));

	public function exists(key:Int):Bool
		return untyped __ruby__("{0}.key?({1})", data, NativeHash.intKey(key));

	public function remove(key:Int):Bool
		return NativeHash.remove(data, NativeHash.intKey(key));

	public function keys():Iterator<Int>
		return new NativeIterator<Int>(NativeHash.keys(data));

	public function iterator():Iterator<T>
		return new NativeIterator<T>(NativeHash.values(data));

	public function keyValueIterator():KeyValueIterator<Int, T>
		return new NativeIterator<NativeHashEntry<Int, T>>(NativeHash.entries(data));

	public function copy():IntMap<T> {
		var out = new IntMap<T>();
		NativeHash.copyInto(out.data, data);
		return out;
	}

	public function toString():String
		return NativeHash.toString(data);

	public function clear():Void
		NativeHash.clear(data);
}
