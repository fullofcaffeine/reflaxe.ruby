// `entries` has a static initializer. The gate makes it depend on a second
// class, then removes the dependency, so the load order in `hx_loader.rb`
// must follow.
class Registry {
	public static var entries:Array<String> = ["base"];

	public static function describe():String {
		return entries.join(",");
	}
}
