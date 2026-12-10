package catalog;

// An enum abstract column type in the package of the model that uses it. The
// nested criteria of `accounts.Owner` must name it as `catalog.ItemKind`.
enum abstract ItemKind(String) {
	var Box = "box";
	var Crate = "crate";
}
