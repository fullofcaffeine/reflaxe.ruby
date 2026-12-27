package reflaxe.ruby.rails;

#if (macro || reflaxe_runtime)
import haxe.macro.Expr.Position;

typedef RailsRouteDecl = {
	/** The path or URL of a `redirect`, with `%{name}` for a segment. **/
	?destination:String,
	/** The HTTP status of a `redirect`. **/
	?status:Int,
	/** True for `resources(..., {shallow: true})`. **/
	?shallow:Bool,
	kind:String,
	target:Null<RailsRouteTarget>,
	extension:Null<RailsRouteExtensionDecl>,
	verb:String,
	verbs:Array<String>,
	path:String,
	name:String,
	controller:String,
	moduleName:String,
	only:Array<String>,
	except:Array<String>,
	param:String,
	options:Array<String>,
	children:Array<RailsRouteDecl>,
	pos:Position
}

typedef RailsRouteExtensionDecl = {
	label:String,
	line:String,
	manifestJson:String,
	topLevelOnly:Bool,
	group:String,
	signature:String,
	split:Bool
}
#end
