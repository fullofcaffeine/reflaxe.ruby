import {JsonRequest} from "railshx/rails/routing/JsonRequest"
import {JsonApi} from "railshx/rails/routing/JsonApi"
import {Register} from "railshx/genes/Register"

export const TodoApi = Register.global("$hxClasses")["shared.TodoApi"] = 
class TodoApi {
	static open() {
		return JsonRequest.send("GET", "/todos.json");
	}
	static get __name__() {
		return "shared.TodoApi"
	}
	static get __interfaces__() {
		return [JsonApi]
	}
	get __class__() {
		return TodoApi
	}
}


//# sourceMappingURL=TodoApi.js.map