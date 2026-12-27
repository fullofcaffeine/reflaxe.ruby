package controllers;

import models.Product;
import rails.action_controller.Status;
import rails.macros.ParamsMacro;

// Haxe controller over a hand-written Rails model.
//
// Demonstrates: typed queries, strong params, a create, and an update against
// `Product`, whose Ruby class stays Rails-owned. The callback and the
// validation in `product.rb` run as for any other caller.
// Type safety: the permitted keys are the columns `Product.f.name` and
// `Product.f.priceCents`; a renamed column fails here.
// IntelliSense: editors should complete `Product.f.*` and the criteria fields.
// Ruby output: ordinary ActiveRecord calls in
// `app/controllers/products_controller.rb`.
// `npm run test:rails-interop` runs these actions with a database.
@:railsController
class ProductsController extends rails.action_controller.Base {
	static final lifecycle = [];

	public function index():Void {
		var products = Product.where({isListed: true}).order(Product.f.name.asc()).toArray();
		render({plain: [for (product in products) product.name + " " + product.displayPrice()].join("\n")});
	}

	public function create():Void {
		var attrs = ParamsMacro.requirePermit(params(), Product.railsParamKey, [Product.f.name, Product.f.priceCents]);
		var product = Product.create(attrs);
		if (product.persisted()) {
			head(Status.created);
		} else {
			head(Status.unprocessableEntity);
		}
	}

	/** Lists every product that is not listed yet. **/
	public function publish():Void {
		for (product in Product.where({isListed: false})) {
			product.update({isListed: true});
		}
		head(Status.noContent);
	}
}
