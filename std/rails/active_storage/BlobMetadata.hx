package rails.active_storage;

import ruby.NativeHash;
import ruby.NativeHashData;

/**
	What Rails knows about the content of a blob: `Blob.metadata()`.

	The value is a Ruby `Hash`. The analyzers of ActiveStorage write its keys, and
	`ActiveStorage::AnalyzeJob` runs them after the attachment is saved. A value is
	null until then, and when the analyzer does not know it.

	```haxe
	var metadata:BlobMetadata = profile.avatar.blob().metadata();
	if (metadata.analyzed) trace(metadata.width + " x " + metadata.height);
	```
**/
@:rubyAllowRaw
abstract BlobMetadata(NativeHashData<String, String>) {
	/** An analyzer read the file. **/
	public var analyzed(get, never):Bool;

	/** Rails set the content type from the bytes of the file. **/
	public var identified(get, never):Bool;

	/** Images and videos, in pixels. **/
	public var width(get, never):Null<Float>;

	/** Images and videos, in pixels. **/
	public var height(get, never):Null<Float>;

	/** Videos and audio, in seconds. **/
	public var duration(get, never):Null<Float>;

	/** The rotation of a video, in degrees. **/
	public var angle(get, never):Null<Int>;

	/** Audio, in bits for each second. **/
	public var bitRate(get, never):Null<Int>;

	/** Audio, in hertz. **/
	public var sampleRate(get, never):Null<Int>;

	/** One value of the `custom` metadata, which the storage service also gets. **/
	public inline function custom(name:String):Null<String> {
		return untyped __ruby__("{0}.dig(\"custom\", {1})&.to_s", this, name);
	}

	/** The text of any value, for example one that an analyzer of the app writes. **/
	public inline function text(name:String):Null<String> {
		return untyped __ruby__("{0}[{1}]&.to_s", this, name);
	}

	public inline function names():Array<String> {
		return NativeHash.keys(this);
	}

	inline function get_analyzed():Bool {
		return untyped __ruby__("({0}[\"analyzed\"] == true)", this);
	}

	inline function get_identified():Bool {
		return untyped __ruby__("({0}[\"identified\"] == true)", this);
	}

	inline function get_width():Null<Float> {
		return untyped __ruby__("{0}[\"width\"]", this);
	}

	inline function get_height():Null<Float> {
		return untyped __ruby__("{0}[\"height\"]", this);
	}

	inline function get_duration():Null<Float> {
		return untyped __ruby__("{0}[\"duration\"]", this);
	}

	inline function get_angle():Null<Int> {
		return untyped __ruby__("{0}[\"angle\"]", this);
	}

	inline function get_bitRate():Null<Int> {
		return untyped __ruby__("{0}[\"bit_rate\"]", this);
	}

	inline function get_sampleRate():Null<Int> {
		return untyped __ruby__("{0}[\"sample_rate\"]", this);
	}
}
