package ruby;

@:rubyAllowRaw
class NativeHash {
	/** Inline map construction so static Haxe map literals need no load-order wrapper. */
	public static inline function create<K, V>():NativeHashData<K, V> {
		return untyped __ruby__("{}");
	}

	/** Inline identity-map construction so ObjectMap visibly owns Ruby key identity. */
	public static inline function createIdentity<K, V>():NativeHashData<K, V> {
		return untyped __ruby__("{}.compare_by_identity");
	}

	/** Inline the canonical write path to the ordinary Ruby `hash[key] = value`. */
	public static inline function set<K, V>(hash:NativeHashData<K, V>, key:K, value:V):Void {
		untyped __ruby__("{0}[{1}] = {2}", hash, key, value);
	}

	/**
		The Hash key of an Int map key. Haxe types a number from JSON or a cast as
		`Int` although it is the Float `1.0`, and `1.0` and `1` are different keys
		of a Ruby Hash. Inline, so an Integer key costs one class test and no call.
	**/
	public static inline function intKey(key:Int):Int {
		return untyped __ruby__("{0}.is_a?(Float) ? HXRuby.int_key({0}) : {0}", key);
	}

	public static function get<K, V>(hash:NativeHashData<K, V>, key:K):Null<V> {
		return untyped __ruby__("{0}[{1}]", hash, key);
	}

	public static function exists<K, V>(hash:NativeHashData<K, V>, key:K):Bool {
		return untyped __ruby__("{0}.key?({1})", hash, key);
	}

	public static function remove<K, V>(hash:NativeHashData<K, V>, key:K):Bool {
		return untyped __ruby__("(if {0}.key?({1}) then {0}.delete({1}); true else false end)", hash, key);
	}

	public static function keys<K, V>(hash:NativeHashData<K, V>):Array<K> {
		return untyped __ruby__("{0}.keys", hash);
	}

	public static function values<K, V>(hash:NativeHashData<K, V>):Array<V> {
		return untyped __ruby__("{0}.values", hash);
	}

	public static function entries<K, V>(hash:NativeHashData<K, V>):Array<NativeHashEntry<K, V>> {
		return untyped __ruby__("{0}.map { |key, value| Ruby::NativeHashEntry.new(key, value) }", hash);
	}

	public static function copyInto<K, V>(target:NativeHashData<K, V>, source:NativeHashData<K, V>):Void {
		untyped __ruby__("{0}.replace({1})", target, source);
	}

	public static function clear<K, V>(hash:NativeHashData<K, V>):Void {
		untyped __ruby__("{0}.clear", hash);
	}

	/**
		Haxe Map text, `[a => 1, b => 2]`. Ruby `Hash#to_s` gives inspect text,
		which also differs between Ruby 3.3 and 3.4, so the keys and the values go
		through the same runtime text rule as `Std.string`.
	**/
	public static function toString<K, V>(hash:NativeHashData<K, V>):String {
		return untyped __ruby__("HXRuby.map_string({0})", hash);
	}
}
