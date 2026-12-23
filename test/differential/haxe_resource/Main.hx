import haxe.Resource;

// haxe.Resource in a build without `--resource` (bead haxe_ruby-jlqg.110): each function raised,
// because the list of files was null.
class Main {
	static function main() {
		Sys.println(Std.string(Resource.listNames()));
		Sys.println(Resource.getString("missing") == null);
		Sys.println(Resource.getBytes("missing") == null);
	}
}
