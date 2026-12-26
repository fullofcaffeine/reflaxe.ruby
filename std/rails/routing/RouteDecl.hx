package rails.routing;

/**
	Compiler-owned Rails route declaration carrier.

	These functions are not a runtime routing DSL. `rails.macros.RoutesDsl`
	expands friendly Haxe calls into these marker calls, and `reflaxe.ruby`
	lowers them into normal Rails `config/routes.rb` statements.
**/
extern class RouteDecl {
	public static function root(target:RouteTarget):RouteDecl;

	public static function verb(method:String, path:String, target:RouteTarget, name:String):RouteDecl;

	public static function match(path:String, target:RouteTarget, verbs:Array<String>, name:String):RouteDecl;

	/** `status` is 301 when the author gave none. **/
	public static function redirect(path:String, destination:String, status:Int, name:String):RouteDecl;

	/** Named routes that `concerns` repeats in a resource. **/
	public static function concern(name:String, children:Array<RouteDecl>):RouteDecl;

	public static function concerns(name:String):RouteDecl;

	/**
		`modelNamespace` is the Rails namespace key of the model that `name`
		comes from (`billing` for `models.billing.Invoice`). The compiler drops
		that prefix from `name` inside the matching `namespace`, as Rails route
		keys expect. It is optional so that older marker calls still compile.
	**/
	public static function resources(name:String, controller:String, only:Array<String>, except:Array<String>, param:String, children:Array<RouteDecl>,
		?modelNamespace:String, ?shallow:Bool):RouteDecl;

	/** The singular form of `resources`, with the same `modelNamespace` rule. **/
	public static function resource(name:String, controller:String, only:Array<String>, except:Array<String>, param:String, children:Array<RouteDecl>,
		?modelNamespace:String):RouteDecl;

	public static function collection(children:Array<RouteDecl>):RouteDecl;

	public static function member(children:Array<RouteDecl>):RouteDecl;

	public static function namespace(name:String, children:Array<RouteDecl>):RouteDecl;

	public static function scope(path:String, moduleName:String, name:String, children:Array<RouteDecl>):RouteDecl;

	public static function controller(controller:String, children:Array<RouteDecl>):RouteDecl;

	public static function defaults(options:Array<String>, children:Array<RouteDecl>):RouteDecl;

	public static function constraints(options:Array<String>, children:Array<RouteDecl>):RouteDecl;

	public static function mount(app:String, path:String, name:String):RouteDecl;

	public static function extension(label:String, line:String, manifestJson:String, topLevelOnly:Bool, group:String, signature:String, split:Bool):RouteDecl;

	public static function rawRuby(line:String):RouteDecl;
}
