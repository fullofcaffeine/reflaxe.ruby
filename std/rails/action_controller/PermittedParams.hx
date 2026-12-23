package rails.action_controller;

/**
	Nominal typed view of Rails `ActionController::Parameters` after `permit`.

	`TModel` records the model scope proven by `ParamsMacro.requirePermit`. The
	Ruby value remains Rails' own parameters object: this extern adds no wrapper,
	runtime allocation, field-reading API, or generated constant. ActiveRecord
	write overloads accept the matching `PermittedParams<TModel>` positionally,
	which preserves Rails' strong-params behavior without routing the boundary
	through `Dynamic` or pretending it is a Haxe string-key anonymous object.
**/
@:native("ActionController::Parameters")
extern class PermittedParams<TModel> {}

/**
	The name that `ModelMacro` writes into the write methods of a model.

	Why: a migration can be the only code that names a model. The migration
	compiler then loads the model after typing, when Haxe has already given
	`PermittedParams` its Ruby name, and the module no longer has the Haxe name.
	An alias keeps its name.
**/
typedef PermittedModelParams<TModel> = PermittedParams<TModel>;
