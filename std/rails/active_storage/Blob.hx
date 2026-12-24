package rails.active_storage;

/*
	Typed facade for Rails' ActiveStorage::Blob instances.

	This is an extern-style contract: Rails owns the runtime object, while Haxe
	gets completion and types for the blob metadata/direct-upload methods that
	are safe to consume from RailsHx app code.
 */
@:native("ActiveStorage::Blob")
extern class Blob {
	@:native("signed_id")
	public function signedId():SignedId;

	public function filename():Filename;

	@:native("content_type")
	public function contentType():Null<String>;

	@:native("byte_size")
	public function byteSize():Int;

	/**
		What the analyzers found in the file. Give the variable the type
		`BlobMetadata` to read it.
	**/
	public function metadata():MetadataResult;

	@:native("service_url_for_direct_upload")
	public function serviceUrlForDirectUpload():String;

	/**
		The headers for the upload to `serviceUrlForDirectUpload()`. Give the
		variable the type `DirectUploadHeaders` to read them.
	**/
	@:native("service_headers_for_direct_upload")
	public function serviceHeadersForDirectUpload():HeadersResult;
}

/**
	1.x gave the headers and the metadata the type `Dynamic`, so code that keeps them
	in another type compiles. That stays the default. With
	`-D reflaxe_ruby_strict_types` they have the exact type.
**/
private typedef HeadersResult = #if reflaxe_ruby_strict_types DirectUploadHeaders #else Dynamic #end;

private typedef MetadataResult = #if reflaxe_ruby_strict_types BlobMetadata #else Dynamic #end;
