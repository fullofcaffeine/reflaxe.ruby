package client;

import js.Browser.console;
import rails.routing.JsonFailure;
import shared.ProjectApi;

// Each function of the API sends one request. `rails-json.js` runs this in Node with
// the `window` of `client/window.js`.
class RequestClient {
	static function main() {
		ProjectApi.index(null, "a&b c")
			.then(page -> {
				console.log(page.total);
				return ProjectApi.order({
					customer: "Ada",
					stage: Open,
					lines: [{sku: "K1", count: 2}],
					express: false
				});
			})
			.then(receipt -> {
				console.log(receipt.count);
				return ProjectApi.many([{sku: "K1", count: 1}, {sku: "K2", count: 1}]);
			})
			.then(result -> {
				console.log(result.skus.join(","));
				return ProjectApi.rename("Ada");
			})
			.then(result -> {
				console.log(result.name);
				return ProjectApi.remove("a/b");
			})
			.then(_ -> ProjectApi.remove("5"))
			.then(_ -> ProjectApi.show(4))
			.then(project -> console.log(project.title), reason -> {
				var failure = Std.downcast(reason, JsonFailure);
				console.log("failed with " + failure.status);
			});
	}
}
