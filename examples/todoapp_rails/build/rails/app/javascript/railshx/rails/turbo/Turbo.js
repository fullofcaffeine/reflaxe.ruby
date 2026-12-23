import {Register} from "railshx/genes/Register"

export const Turbo = Register.global("$hxClasses")["rails.turbo.Turbo"] = 
class Turbo {
	static on(event, handler, document) {
		((document == null) ? window.document : document).addEventListener(event, handler);
	}
	static onTyped(event, handler, document) {
		((document == null) ? window.document : document).addEventListener(event, function (event) {
			handler(event);
		});
	}
	static onLoad(handler) {
		Turbo.on("turbo:load", handler);
	}
	static onBeforeFetchRequest(handler) {
		Turbo.onTyped("turbo:before-fetch-request", handler);
	}
	static addFetchRequestHeader(event, name, value) {
		if (event.detail.fetchOptions != null) {
			let headers = Object.assign({}, event.detail.fetchOptions.headers);
			headers[name] = value;
			event.detail.fetchOptions.headers = headers;
		};
	}
	static onSubmitStart(handler) {
		window.document.addEventListener("turbo:submit-start", function (event) {
			handler(event);
		});
	}
	static onSubmitEnd(handler) {
		window.document.addEventListener("turbo:submit-end", function (event) {
			handler(event);
		});
	}
	static get __name__() {
		return "rails.turbo.Turbo"
	}
	get __class__() {
		return Turbo
	}
}


//# sourceMappingURL=Turbo.js.map