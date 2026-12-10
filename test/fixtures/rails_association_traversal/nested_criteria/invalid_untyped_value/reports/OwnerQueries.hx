package reports;

import accounts.Owner;

// Invalid: `tier` has no declared type, and its literal initializer makes it a
// String column. Earlier releases typed it `Dynamic` in the criteria.
class OwnerQueries {
	public static function boxOwners():Int {
		return Owner.where({tier: 1}).count();
	}
}
