@:railsModel("posts")
class Post extends rails.active_record.Base<Post> {
	@:railsColumn
	public var title:String;

	@:validate
	function checkTitle(maximum:Int):Void {}
}

class Main {
	static function main() {}
}
