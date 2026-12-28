import {JsonFailure} from "railshx/rails/routing/JsonFailure"
import {Register} from "railshx/genes/Register"

/**
What a function of a `JsonApi` does in the browser. The macro writes the calls.

Rails refuses a request that changes data without the token of the page
(`csrf_meta_tags`), so each request that is no GET has it. The browser sends the
cookies only to the own server, and so the paths have no host.
*/
export const JsonRequest = Register.global("$hxClasses")["rails.routing.JsonRequest"] = 
class JsonRequest {
	static send(method, path, body) {
		let headers = new Headers();
		headers.set("Accept", "application/json");
		let init = {"method": method, "headers": headers};
		if (body != null) {
			headers.set("Content-Type", "application/json");
			init.body = JSON.stringify(body);
		};
		if (method != "GET") {
			let tmp = window.document.querySelector("meta[name=csrf-token]");
			let token = (tmp != null) ? tmp.getAttribute("content") : null;
			if (token != null) {
				headers.set("X-CSRF-Token", token);
			};
		};
		return window.fetch(path, init).then(function (response) {
			if (!response.ok) {
				return Promise.reject(new JsonFailure(response));
			};
			return response.text().then(function (text) {
				if (text == "") {
					return null;
				} else {
					return JSON.parse(text);
				};
			});
		});
	}
	static get __name__() {
		return "rails.routing.JsonRequest"
	}
	get __class__() {
		return JsonRequest
	}
}


//# sourceMappingURL=JsonRequest.js.map