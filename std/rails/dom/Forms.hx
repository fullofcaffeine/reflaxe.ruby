package rails.dom;

import js.html.Element;
import js.html.FormElement;

/**
	Browser form operations that the DOM externs of Haxe 4.3.7 do not have.

	The two casts below are the only unchecked step. They give an element that
	the page already has the type with the missing member. They are not checked
	with `Std.downcast`, because `instanceof` is false for an element of another
	document, such as an iframe, and the call then would do nothing.
**/
class Forms {
	/** Submits the form as a click on its button does: with validation and with a `submit` event for Turbo. **/
	public static function requestSubmit(form:FormElement):Void {
		requestSubmitElement(form);
	}

	@:allow(rails.hotwire)
	static function requestSubmitElement(form:Element):Void {
		(cast form : SubmittableForm).requestSubmit();
	}

	/** For a field that a selector found: a text area, or any other element with a `value`. **/
	@:allow(rails.hotwire)
	static function setValue(field:Element, value:String):Void {
		(cast field : ValueField).value = value;
	}
}

private extern class SubmittableForm extends FormElement {
	function requestSubmit():Void;
}

private extern class ValueField extends Element {
	var value:String;
}
