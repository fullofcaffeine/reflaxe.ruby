// haxe.io.Bytes: every method, with positions in and out of range. The
// interpreter itself stops at a write of a Float or an Int that starts in range
// and ends out of range, so only some of those positions are here.
import haxe.io.Bytes;
import haxe.io.Encoding;

class Main {
	static function check(name:String, value:Void->Dynamic) {
		var text = try Std.string(value()) catch (e:Dynamic) "error " + e;
		Sys.println(name + ": " + text);
	}

	static function sample()
		return Bytes.ofHex("000102030405060708090a0b0c0d0e0f");

	static function main() {
		check("hex", () -> sample().toHex());
		check("hex capitals", () -> Bytes.ofHex("AbCdEF").toHex());
		check("hex odd", () -> Bytes.ofHex("abc"));
		check("hex other characters", () -> Bytes.ofHex("zz!!").toHex());
		check("hex empty", () -> Bytes.ofHex("").length);
		for (p in [-1, 16, 100])
			check('get $p', () -> sample().get(p));
		for (p in [-1, 16, 100])
			check('set $p', () -> {
				var b = sample();
				b.set(p, 7);
				b.toHex() + b.length;
			});
		check("set masks", () -> {
			var b = sample();
			b.set(0, -1);
			b.set(1, 300);
			b.toHex();
		});
		for (q in [
			[0, 0, 0],
			[1, 2, 3],
			[2, 1, 3],
			[0, 0, 17],
			[-1, 0, 2],
			[0, -1, 2],
			[0, 0, -1],
			[15, 0, 2],
			[0, 15, 2],
			[16, 16, 0]
		])
			check('blit $q', () -> {
				var b = sample();
				b.blit(q[0], b, q[1], q[2]);
				b.toHex();
			});
		for (q in [
			[0, 0, 5],
			[1, 3, 255],
			[1, 3, 300],
			[1, 3, -1],
			[0, 17, 1],
			[-1, 2, 1],
			[0, -1, 1],
			[15, 2, 1]
		])
			check('fill $q', () -> {
				var b = sample();
				b.fill(q[0], q[1], q[2]);
				b.toHex() + "/" + b.length;
			});
		for (q in [[0, 0], [0, 16], [1, 3], [16, 0], [-1, 2], [0, -1], [15, 2], [17, 0]])
			check('sub $q', () -> sample().sub(q[0], q[1]).toHex());
		check("sub copy", () -> {
			var b = sample();
			var s = b.sub(0, 2);
			s.set(0, 9);
			b.get(0);
		});
		for (q in [
			["", ""],
			["01", "02"],
			["02", "01"],
			["01", "0101"],
			["ff", "0101"],
			["0101", "ff"],
			["0102", "0102"],
			["80", "7f"]
		])
			check('compare $q', () -> {
				var x = Bytes.ofHex(q[0]).compare(Bytes.ofHex(q[1]));
				x < 0 ? -1 : x > 0 ? 1 : 0;
			});
		for (p in [0, 8, 9, 12, 16, -1])
			check('getDouble $p', () -> sample().getDouble(p));
		for (p in [0, 12, 13, 16, -1])
			check('getFloat $p', () -> sample().getFloat(p));
		for (p in [0, 14, 15, 16, -1])
			check('getUInt16 $p', () -> sample().getUInt16(p));
		for (p in [0, 12, 13, 16, -1])
			check('getInt32 $p', () -> sample().getInt32(p));
		for (p in [0, 8, 9, 16, -1])
			check('getInt64 $p', () -> haxe.Int64.toStr(sample().getInt64(p)));
		check("minus one", () -> Bytes.ofHex("ffffffff").getInt32(0));
		check("lowest Int", () -> Bytes.ofHex("00000080").getInt32(0));
		for (p in [0, 8, 9, 12]) {
			check('setDouble $p', () -> {
				var b = sample();
				b.setDouble(p, -1.5);
				b.toHex() + b.length;
			});
			check('setFloat $p', () -> {
				var b = sample();
				b.setFloat(p, 0.1);
				b.toHex() + b.length;
			});
			check('setUInt16 $p', () -> {
				var b = sample();
				b.setUInt16(p, 0x1fffe);
				b.toHex() + b.length;
			});
			check('setInt32 $p', () -> {
				var b = sample();
				b.setInt32(p, -2);
				b.toHex() + b.length;
			});
			check('setInt64 $p', () -> {
				var b = sample();
				b.setInt64(p, haxe.Int64.make(-2, 5));
				b.toHex() + b.length;
			});
		}
		check("round trip", () -> {
			var b = Bytes.alloc(8);
			b.setDouble(0, Math.PI);
			b.getDouble(0) == Math.PI;
		});
		check("nan", () -> {
			var b = Bytes.alloc(8);
			b.setDouble(0, Math.NaN);
			Math.isNaN(b.getDouble(0));
		});
		check("inf", () -> {
			var b = Bytes.alloc(4);
			b.setFloat(0, Math.POSITIVE_INFINITY);
			b.getFloat(0);
		});
		check("whole double", () -> {
			var b = Bytes.alloc(8);
			b.setDouble(0, 3);
			b.toHex();
		});
		for (e in [null, Encoding.UTF8, Encoding.RawNative]) {
			check('ofString $e', () -> Bytes.ofString("aé😀", e).toHex());
			check('getString $e', () -> {
				var b = Bytes.ofString("aé😀", e);
				b.getString(0, b.length, e);
			});
		}
		check("read other encoding", () -> Bytes.ofString("ab").getString(0, 2, RawNative).length);
		for (q in [[0, 0], [0, 17], [-1, 1], [0, -1], [16, 0]])
			check('getString $q', () -> Bytes.ofString("0123456789abcdef").getString(q[0], q[1]));
		check("nul", () -> Bytes.ofHex("410042").toString().length);
		check("nul getString", () -> Bytes.ofHex("410042").getString(0, 3).length);
		check("alloc", () -> Bytes.alloc(3).toHex());
		check("ofData", () -> {
			var b = sample();
			var d = Bytes.ofData(b.getData());
			d.set(0, 9);
			d.toHex() + b.get(0) + d.length;
		});
		check("fastGet", () -> Bytes.fastGet(sample().getData(), 3));
		check("data[]", () -> sample().getData()[3]);
		check("readString", () -> sample().sub(0, 0).toString());
		check("str", () -> Std.string(Bytes.ofString("hey")));
		check("set out of range, then text", () -> {
			var b = Bytes.ofString("ab");
			b.set(2, 65);
			b.toString();
		});
		var b = sample();
		var sum = 0;
		for (i in 0...b.length)
			sum += b.get(i);
		check("sum", () -> sum);
	}
}
