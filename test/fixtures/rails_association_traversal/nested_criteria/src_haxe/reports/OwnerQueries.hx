package reports;

import accounts.Owner;
import catalog.ItemKind;

// Valid: the nested criteria take the declared column types of `catalog.Item`,
// and the untyped `tier` column takes the type of its literal initializer.
// Ruby output: `Owner.where(items: {kind: "box", ...})`, `Owner.where(tier: "gold")`.
class OwnerQueries {
	public static function boxOwners():Int {
		return Owner.where({items: {kind: ItemKind.Box, label: {text: "fragile"}}}).count();
	}

	public static function goldOwners():Int {
		return Owner.where({tier: "gold"}).count();
	}
}
