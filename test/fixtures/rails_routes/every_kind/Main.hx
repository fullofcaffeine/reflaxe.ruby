import rails.routing.RouteParam;
import routes.Routes;

/** Calls the generated helpers of every kind of route. app.rb gives this class the helpers of Rails. **/
class Main {
	public static function paths():Array<String> {
		var id = 5;
		return [
			Routes.notesPath(),
			Routes.notePath(id),
			Routes.localizedRootPath(),
			Routes.articlePath(RouteParam.model(id + 1)),
			Routes.docPath("a/b"),
			Routes.fileEditPath("a/b"),
			Routes.treeNodePath("a/b", id),
			Routes.kwPath("k"),
			Routes.kw2Path("n", 1, 2),
			Routes.userIdPath(id),
			Routes.userId_path(),
			Routes.v1Path(),
			Routes.v1_path(),
			Routes._1x_path(),
			Routes.tracedPath(),
			Routes.propPath(),
			Routes.POSTPath(),
			Routes.blorghPath(),
			Routes.fmtPath(id, "json")
		];
	}

	/** An optional segment before a required one: the generator prints a notice that these can raise. **/
	public static function middleSegments():Array<String> {
		return [Routes.middlePath(5), Routes.nestedTwoPath(5)];
	}

	public static function url():String {
		return Routes.noteUrl("a b");
	}

	static function main() {}
}
