import {Register} from "railshx/genes/Register"

/**
The reason of a rejected `JsonApi` call: the server answered with a status that is no success.
*/
export const JsonFailure = Register.global("$hxClasses")["rails.routing.JsonFailure"] = 
class JsonFailure extends Register.inherits() {
	[Register.new](response) {
		this.status = response.status;
		this.response = response;
	}
	static get __name__() {
		return "rails.routing.JsonFailure"
	}
	get __class__() {
		return JsonFailure
	}
}
JsonFailure.prototype.status = null;
JsonFailure.prototype.response = null;


//# sourceMappingURL=JsonFailure.js.map