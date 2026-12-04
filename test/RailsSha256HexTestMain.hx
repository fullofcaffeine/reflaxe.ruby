import haxe.io.Bytes;
import reflaxe.ruby.rails.Sha256Hex.sha256Hex;

/**
	Proves that the manifest hash of the compiler is plain SHA-256 and equals
	`haxe.crypto.Sha256` for every input, so `.railshx/manifest.json` did not
	change when the compiler stopped using the standard class.
**/
class RailsSha256HexTestMain {
	static function main():Void {
		// FIPS 180-4 examples.
		eq("empty", sha256Hex(Bytes.ofString("")), "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855");
		eq("abc", sha256Hex(Bytes.ofString("abc")), "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad");
		eq("two blocks", sha256Hex(Bytes.ofString("abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq")),
			"248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1");
		// Every length across the padding limits, then larger and non-ASCII inputs.
		var seed = 20261203;
		for (length in 0...200) {
			var bytes = Bytes.alloc(length);
			for (index in 0...length) {
				seed = (seed * 1103515245 + 12345) & 0x7fffffff;
				bytes.set(index, (seed >> 8) & 0xff);
			}
			same("length " + length, bytes);
		}
		same("non-ASCII view", Bytes.ofString("<p>café 日本語 😀</p>\n"));
		same("large file", Bytes.ofString([for (line in 0...1500) "  def method_" + line + "(value) = value # é"].join("\n")));
	}

	static function same(label:String, bytes:Bytes):Void {
		eq(label, sha256Hex(bytes), haxe.crypto.Sha256.make(bytes).toHex());
	}

	static function eq(label:String, actual:String, expected:String):Void {
		if (actual != expected) {
			throw label + ': expected "' + expected + '", got "' + actual + '"';
		}
	}
}
