/** The legacy spelling must also erase enum constructors. */
@:railsNoEmit
enum Token {
	Open;
	Named(name:String);
}
