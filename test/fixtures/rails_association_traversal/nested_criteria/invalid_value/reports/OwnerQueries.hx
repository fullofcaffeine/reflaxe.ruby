package reports;

import accounts.Owner;

// Invalid: `kind` is a `catalog.ItemKind` column, and a String is not one.
class OwnerQueries {
	public static function boxOwners():Int {
		return Owner.where({items: {kind: "box"}}).count();
	}
}
