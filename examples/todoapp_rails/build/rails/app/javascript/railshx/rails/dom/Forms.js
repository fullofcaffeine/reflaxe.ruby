import {Register} from "railshx/genes/Register"

/**
Browser form operations that the DOM externs of Haxe 4.3.7 do not have.

The two casts below are the only unchecked step. They give an element that
the page already has the type with the missing member. They are not checked
with `Std.downcast`, because `instanceof` is false for an element of another
document, such as an iframe, and the call then would do nothing.
*/
export const Forms = Register.global("$hxClasses")["rails.dom.Forms"] = 
class Forms {
	static requestSubmitElement(form) {
		form.requestSubmit();
	}
	
	/**
	For a field that a selector found: a text area, or any other element with a `value`.
	*/
	static setValue(field, value) {
		field.value = value;
	}
	static get __name__() {
		return "rails.dom.Forms"
	}
	get __class__() {
		return Forms
	}
}


//# sourceMappingURL=Forms.js.map