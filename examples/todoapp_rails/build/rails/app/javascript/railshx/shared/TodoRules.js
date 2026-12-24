import {Register} from "railshx/genes/Register"
import {UnicodeString} from "railshx/UnicodeString"
import {StringTools} from "railshx/StringTools"

export const TodoRules = Register.global("$hxClasses")["shared.TodoRules"] = 
class TodoRules {
	
	/**
	The message for a bad title, or null.
	*/
	static titleProblem(title) {
		if (title == null || StringTools.trim(title) == "") {
			return "can't be blank";
		};
		if (UnicodeString.get_length(title) > 120) {
			return "is too long (maximum is " + 120 + " characters)";
		} else {
			return null;
		};
	}
	static get __name__() {
		return "shared.TodoRules"
	}
	get __class__() {
		return TodoRules
	}
}


//# sourceMappingURL=TodoRules.js.map