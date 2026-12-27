package rails.active_storage;

import ruby.NativeHash;
import ruby.NativeHashData;

/**
	The HTTP headers that a browser sends with a direct upload.

	`Blob.serviceHeadersForDirectUpload()` returns a Ruby `Hash` with text keys and
	text values, for example `{"Content-Type" => "image/png"}`. The storage service
	decides which headers it has. Send all of them: a service refuses an upload
	that misses one.

	```haxe
	var headers:DirectUploadHeaders = blob.serviceHeadersForDirectUpload();
	for (name in headers.names()) {
		trace(name + ": " + headers[name]);
	}
	```
**/
abstract DirectUploadHeaders(NativeHashData<String, String>) {
	/** The value of the header `name`, or null when the service does not use it. Write the name as Rails does: `Content-Type`. **/
	@:arrayAccess
	public inline function get(name:String):Null<String> {
		return NativeHash.get(this, name);
	}

	public inline function names():Array<String> {
		return NativeHash.keys(this);
	}
}
