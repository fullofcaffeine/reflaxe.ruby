package rails;

class ActiveRecord {}

typedef ColumnOptions<T> = {
	@:optional var nullable:Bool;
	@:optional var defaultValue:T;
	@:optional var primaryKey:Bool;
	@:optional var index:Bool;
	@:optional var unique:Bool;
	@:optional var dbType:String;
}

/**
	The declared type of a `@:belongsTo` model field: an alias of the target model.

	The association is declared by the `@:belongsTo` metadata. The model build
	macro (`rails.macros.ModelMacro`) gives the reader the target model type, so
	`message.user.name` is checked against the `User` fields and emits the plain
	Rails call `message.user.name`. For `@:belongsTo({optional: true})` the
	reader is `Null<T>`, because Rails returns `nil` when the foreign key is
	empty. A required association (the Rails default) is `T`.
**/
typedef BelongsTo<T> = T;

/**
	The declared type of a `@:hasOne` model field: an alias of the target model.

	Rails returns `nil` when no row points at the owner, so the model build
	macro always types a `@:hasOne` reader as `Null<T>`.
**/
typedef HasOne<T> = T;

/**
	The type of a `@:hasMany` model field: the typed relation of the target model.

	`@:genericBuild` runs a macro when `HasMany<Todo>` is first used. The macro
	returns `Relation<Todo, C>`, where `C` is the same criteria type that
	`Todo.where(...)` takes. So `user.todos.where({completed: false})`,
	`.order(Todo.f.title.asc())`, `.count()` and iteration are checked like any
	other `Todo` relation, and emit plain Rails association calls. A plain
	typedef cannot do this, because the criteria type is generated per model.
**/
@:genericBuild(rails.macros.AssociationTypeMacro.hasMany())
class HasMany<T> {}

extern class Validation<T> {}
