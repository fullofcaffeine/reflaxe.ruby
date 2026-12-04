// Checks StringTools.urlEncode of a space and of the characters that only some URL
// encoders keep. From the strings area of the 2026-11-29 compiler review.
class Main {
	static function s(x:String):String
		return x;

	static function main() {
		Sys.println(StringTools.urlEncode(s("a b")));
		Sys.println(StringTools.urlEncode(s("-_.~!*'()+")));
	}
}
