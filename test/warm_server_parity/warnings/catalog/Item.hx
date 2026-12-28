package catalog;

import accounts.Owner;

// RHX2016 at `mood`: `ReadsOwner` leads to `Owner` before the model macro of this
// class runs. The build macro of `Owner` then reads this file, which does not
// say where `Mood` comes from.
@:railsModel("items")
class Item extends rails.active_record.Base<Item> implements ReadsOwner {
	@:railsColumn({primaryKey: true, dbType: "bigint"})
	public var id:Int;

	@:railsColumn({nullable: true})
	public var mood:Null<Mood>;

	@:railsColumn({index: true})
	public var ownerId:Int;

	@:belongsTo({foreignKey: "ownerId", inverseOf: "items"})
	public var owner:rails.ActiveRecord.BelongsTo<Owner>;
}
