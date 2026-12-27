// BytesBuffer, BytesOutput, BytesInput, and the std classes that read bytes. A
// byte keeps its low eight bits on the way in.
import haxe.io.*;

class Main {
	static function check(name:String, value:Void->Dynamic) {
		var text = try Std.string(value()) catch (e:Dynamic) "error " + e;
		Sys.println(name + ": " + text);
	}

	static function main() {
		check("buf", () -> {
			var b = new BytesBuffer();
			b.addByte(300);
			b.addByte(-1);
			b.addString("é");
			b.addInt32(-2);
			b.addInt64(haxe.Int64.make(1, 2));
			b.addFloat(1.5);
			b.addDouble(-2.5);
			b.add(Bytes.ofString("xy"));
			b.addBytes(Bytes.ofString("abcdef"), 1, 2);
			var l = b.length;
			b.getBytes().toHex() + " " + l;
		});
		check("bufraw", () -> {
			var b = new BytesBuffer();
			b.addString("aé", RawNative);
			b.getBytes().toHex();
		});
		check("addBytes oob", () -> {
			var b = new BytesBuffer();
			b.addBytes(Bytes.alloc(2), 1, 2);
			1;
		});
		check("compare buf", () -> {
			var b = new BytesBuffer();
			b.addByte(257);
			b.getBytes().compare(Bytes.ofHex("01"));
		});
		var out = new BytesOutput();
		check("out", () -> {
			out.writeByte(300);
			out.writeInt8(-3);
			out.writeInt16(-300);
			out.writeUInt16(40000);
			out.writeInt24(-70000);
			out.writeUInt24(70000);
			out.writeInt32(-123456);
			out.writeFloat(1.25);
			out.writeDouble(Math.PI);
			out.writeString("hé");
			out.writeFullBytes(Bytes.ofHex("0a0b0c"), 1, 2);
			out.bigEndian = true;
			out.writeInt32(77);
			out.writeDouble(1.5);
			out.writeFloat(-1.5);
			out.writeUInt16(258);
			out.length;
		});
		var bytes = out.getBytes();
		check("hex", () -> bytes.toHex());
		var i = new BytesInput(bytes);
		check("in", () -> [
			i.readByte(),
			i.readInt8(),
			i.readInt16(),
			i.readUInt16(),
			i.readInt24(),
			i.readUInt24(),
			i.readInt32()
		].join(","));
		check("inf", () -> i.readFloat());
		check("ind", () -> i.readDouble());
		check("ins", () -> i.readString(3));
		check("inb", () -> i.read(2).toHex());
		i.bigEndian = true;
		check("be", () -> [i.readInt32(), i.position, i.length].join(","));
		check("bed", () -> i.readDouble());
		check("bef", () -> i.readFloat());
		check("beu", () -> i.readUInt16());
		check("eof", () -> i.readByte());
		check("lines", () -> {
			var q = new BytesInput(Bytes.ofString("a\nb\r\nc"));
			[q.readLine(), q.readLine(), q.readLine()].join("|");
		});
		check("until", () -> {
			var q = new BytesInput(Bytes.ofString("ab,cd"));
			q.readUntil(",".code) + q.readAll().toString();
		});
		check("subin", () -> new BytesInput(Bytes.ofString("abcdef"), 2, 3).readAll().toString());
		check("badin", () -> new BytesInput(Bytes.ofString("abcdef"), 5, 3));
		check("pos", () -> {
			var q = new BytesInput(Bytes.ofString("abcdef"));
			q.position = 4;
			q.readByte();
		});
		check("readBytes", () -> {
			var q = new BytesInput(Bytes.ofString("abc"));
			var b = Bytes.alloc(5);
			q.readBytes(b, 1, 4) + b.toHex();
		});
		check("rawstr", () -> {
			var q = new BytesOutput();
			q.writeString("aé", RawNative);
			var b = q.getBytes();
			b.toHex() + new BytesInput(b).readString(b.length, RawNative);
		});
		check("md5", () -> haxe.crypto.Md5.make(Bytes.ofString("abc")).toHex());
		check("sha1", () -> haxe.crypto.Sha1.make(Bytes.ofString("abc")).toHex());
		check("sha256", () -> haxe.crypto.Sha256.make(Bytes.ofString("abc")).toHex());
		check("b64", () -> haxe.crypto.Base64.encode(Bytes.ofHex("fffefd")) + haxe.crypto.Base64.decode("aGk=").toString());
		check("adler", () -> haxe.crypto.Adler32.make(Bytes.ofString("abc")));
		check("bufinput", () -> {
			var q = new BufferInput(new BytesInput(Bytes.ofString("abcdef")), Bytes.alloc(2));
			q.readByte();
			q.readByte();
			q.readByte();
		});
	}
}
