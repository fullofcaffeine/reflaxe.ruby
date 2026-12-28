package client;

import js.Browser;
import js.html.Element;
import js.html.Event;
import js.html.EventTarget;
import js.html.InputElement;
import js.html.ScrollBehavior;
import js.html.ScrollLogicalPosition;
import rails.hotwire.TextAreaComposer;
import rails.turbo.Turbo;
import rails.turbo.TurboSubmitEvent;
import reflaxe.js.Async;
import reflaxe.js.Async.await;
import shared.TodoApi;
import shared.TodoHooks;
import shared.TodoRules;

// The browser code of the board. Rails sends it with the import map.
//
// A form can finish as a Turbo Stream, or as a new page. For a new page, a
// flag in the session storage tells the next page what to announce.
class TodoClient {
	static inline final PERMANENT = "data-turbo-permanent";

	public static function main():Void {
		boot();
		Turbo.onLoad(_ -> boot());
		Turbo.onSubmitStart(event -> {
			captureTodoSubmit(submittedForm(event));
			endDraft(submittedForm(event));
		});
		Turbo.onSubmitEnd(event -> announceSubmit(submittedForm(event), event.detail.success));
		Turbo.onBeforeFetchRequest(event -> Turbo.addFetchRequestHeader(event, "X-RailsHx-Client", "todoapp"));
		// On the document, because a Turbo Stream replaces the form.
		Browser.document.addEventListener("input", checkTitle);
		Browser.document.addEventListener("input", keepDraft);
	}

	static function boot():Void {
		bindEach(TodoHooks.classSelector(TodoHooks.formClass), form -> {
			form.addEventListener("submit", () -> captureTodoSubmit(form));
		});
		bindEach(TodoHooks.attrSelector(TodoHooks.sessionAttr), form -> {
			form.addEventListener("submit", () -> store(TodoHooks.sessionStorageKey, "1"));
		});
		bindEach(TodoHooks.classSelector(TodoHooks.chatFormClass), form -> {
			form.addEventListener("submit", () -> store(TodoHooks.chatStorageKey, "1"));
			TextAreaComposer.bindEnterSubmit(form);
		});
		bindEach(TodoHooks.attrSelector(TodoHooks.scrollAttr), link -> {
			link.addEventListener("click", (event:Event) -> scrollToTarget(link, event));
		});
		announceLastPage();
	}

	// The browser shows the message at the field and does not send the form. The
	// model checks the same rule again, because a request can skip the browser.
	static function checkTitle(event:Event):Void {
		var input = Std.downcast(event.target, InputElement);
		if (input != null && input.id == TodoHooks.todoTitleId) {
			var problem = TodoRules.titleProblem(input.value);
			input.setCustomValidity(problem == null ? "" : "Title " + problem);
		}
	}

	// A change on another open board refreshes this page. Turbo then leaves a form
	// with this attribute as it is, so half-written text stays.
	static function keepDraft(event:Event):Void {
		var field = Std.downcast(event.target, Element);
		var form = field == null ? null : field.closest("form");
		if (form != null) {
			form.setAttribute(PERMANENT, "");
		}
	}

	// The answer to a sent form can be the same form with its errors.
	static function endDraft(form:Null<Element>):Void {
		if (form != null) {
			form.removeAttribute(PERMANENT);
		}
	}

	static function captureTodoSubmit(form:Null<Element>):Void {
		if (form != null && form.classList.contains(TodoHooks.formClass)) {
			store(TodoHooks.submitStorageKey, "1");
			store(TodoHooks.submitScrollStorageKey, Std.string(Browser.window.scrollY));
		}
	}

	static function announceSubmit(form:Null<Element>, success:Null<Bool>):Void {
		if (form == null) {
			return;
		}
		if (success == false) {
			// The form is back with its errors. So the next page must not announce a new task.
			take(TodoHooks.submitStorageKey);
			take(TodoHooks.submitScrollStorageKey);
		} else if (form.classList.contains(TodoHooks.formClass)) {
			announceTask();
		} else if (form.getAttribute(TodoHooks.sessionAttr) == "true") {
			flash("Session updated");
		} else if (form.classList.contains(TodoHooks.chatFormClass)) {
			TextAreaComposer.clear(form);
			announceChat();
		}
	}

	static function announceLastPage():Void {
		var scroll = take(TodoHooks.submitScrollStorageKey);
		if (take(TodoHooks.submitStorageKey) != null) {
			if (scroll != null) {
				Browser.window.scrollTo(0, Std.parseFloat(scroll));
			}
			announceTask();
		}
		if (take(TodoHooks.sessionStorageKey) != null) {
			flash("Session updated");
		}
		if (take(TodoHooks.chatStorageKey) != null) {
			announceChat();
		}
	}

	// The second text needs an answer of the server, so the first one does not wait for it.
	static function announceTask():Void {
		flash("Task added to open work");
		TodoApi.open().then(todos -> flash('Task added. Open tasks: ${todos.length}'));
	}

	static function announceChat():Void {
		flash("Room note posted");
		var panel = Browser.document.querySelector(TodoHooks.idSelector(TodoHooks.chatPanelId));
		if (panel != null) {
			panel.classList.add("is-warm");
			removeClassAfterDelay(panel, "is-warm", 900);
		}
	}

	static function flash(message:String):Void {
		var flash = Browser.document.querySelector(TodoHooks.attrSelector(TodoHooks.flashAttr));
		if (flash != null) {
			flash.textContent = message;
			flash.removeAttribute("hidden");
			hideAfterDelay(flash, 2200);
		}
	}

	static function scrollToTarget(link:Element, event:Event):Void {
		var href = link.getAttribute("href");
		var target = href == null || href.charAt(0) != "#" ? null : Browser.document.querySelector(href);
		if (target != null) {
			event.preventDefault();
			target.focus();
			target.scrollIntoView({behavior: ScrollBehavior.SMOOTH, block: ScrollLogicalPosition.START});
		}
	}

	@:async
	static function hideAfterDelay(element:Element, milliseconds:Int):Void {
		await(Async.delay(milliseconds));
		element.setAttribute("hidden", "hidden");
	}

	@:async
	static function removeClassAfterDelay(element:Element, className:String, milliseconds:Int):Void {
		await(Async.delay(milliseconds));
		element.classList.remove(className);
	}

	// Turbo can load the same element twice, so each one is marked.
	static function bindEach(selector:String, bind:Element->Void):Void {
		var elements = Browser.document.querySelectorAll(selector);
		for (i in 0...elements.length) {
			var element = Std.downcast(elements.item(i), Element);
			if (element != null && element.getAttribute(TodoHooks.boundAttr) != "true") {
				element.setAttribute(TodoHooks.boundAttr, "true");
				bind(element);
			}
		}
	}

	static function submittedForm(event:TurboSubmitEvent):Null<Element> {
		var submission = event.detail.formSubmission;
		var form:Null<EventTarget> = submission == null ? null : submission.formElement;
		return Std.downcast(form == null ? event.target : form, Element);
	}

	// A browser can block the session storage. The app works without it.
	static function store(key:String, value:String):Void {
		try {
			Browser.window.sessionStorage.setItem(key, value);
		} catch (_:js.lib.Error) {}
	}

	static function take(key:String):Null<String> {
		try {
			var value = Browser.window.sessionStorage.getItem(key);
			Browser.window.sessionStorage.removeItem(key);
			return value;
		} catch (_:js.lib.Error) {
			return null;
		}
	}
}
