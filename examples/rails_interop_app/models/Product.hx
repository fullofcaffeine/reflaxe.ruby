package models;

// Contract for a hand-written Rails model.
//
// Demonstrates: `extern` with `@:railsModel`. Rails owns
// `rails/app/models/product.rb`; RailsHx emits no Ruby for this class.
// `bin/rails generate hxruby:adopt --schema --models Product` writes the
// columns of such a file from `db/schema.rb`.
// Type safety: `Product.create({nmae: "Tea"})` and `product.priceCents = "5"`
// fail the compile. The Ruby method and its return type are written by hand,
// and nothing compares them with the Ruby class.
// IntelliSense: editors should complete the columns, `Product.f.*`,
// `Product.where`, and `displayPrice()`.
// Ruby output: none. Callers use the Ruby constant `Product`.
@:railsModel("products")
@:railsTimestamps
extern class Product extends rails.active_record.Base<Product> {
	@:railsColumn({primaryKey: true, dbType: "bigint"})
	public var id:Int;

	@:railsColumn({nullable: false})
	public var name:String;

	@:railsColumn({nullable: false})
	public var priceCents:Int;

	@:railsColumn({nullable: false, defaultValue: false})
	public var isListed:Bool;

	@:native("display_price")
	public function displayPrice():String;
}
