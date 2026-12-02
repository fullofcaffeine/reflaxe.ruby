package reflaxe.ruby.rails;

#if (macro || reflaxe_runtime)
/**
	A route's `controller#action` pair.

	A typed `to(Controller, action)` target holds an absolute Rails controller
	path. An `externalTo("...")` target sets `external` and holds the literal as
	written, which Rails resolves relative to the enclosing module.
**/
typedef RailsRouteTarget = {
	controller:String,
	action:String,
	?external:Bool
}
#end
