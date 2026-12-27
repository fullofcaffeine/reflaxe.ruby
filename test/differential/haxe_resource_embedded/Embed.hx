class Embed {
	public static macro function files() {
		haxe.macro.Context.addResource("text", haxe.io.Bytes.ofString("héllo\n\"#{1}\""));
		haxe.macro.Context.addResource("binary", haxe.io.Bytes.ofHex("00ff80"));
		haxe.macro.Context.addResource("empty", haxe.io.Bytes.alloc(0));
		return macro null;
	}
}
