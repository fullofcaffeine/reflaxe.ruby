package client;

import js.Browser;
import js.html.Element;
import js.html.Event;
import js.html.EventTarget;
import js.html.ScrollBehavior;
import js.html.ScrollLogicalPosition;
import rails.hotwire.TextAreaComposer;
import rails.turbo.Turbo;
import reflaxe.js.Async;
import reflaxe.js.Async.await;
import shared.TodoHooks;

// Haxe-authored Rails/Turbo client behavior.
//
// Demonstrates: RailsHx can use Haxe for browser JavaScript while staying
// Turbo-idiomatic through typed `rails.turbo.Turbo` event and stream helpers.
// Type safety: DOM values are typed as `Element`/`Event` where possible;
// storage keys and behavior hooks are centralized constants instead of repeated
// magic strings; Turbo submit/fetch details use typed structural contracts.
// IntelliSense: editors should complete `Turbo.onLoad`, `Turbo.onSubmitStart`,
// `Turbo.onBeforeFetchRequest`, `Browser.document`, `Element` methods, and the
// helper functions below.
// JS/Rails output: compiled JavaScript pinned through Rails importmap and run
// alongside Turbo.
class TodoClient {
	public static function main():Void {
		boot();
		Turbo.onLoad(function(_:Event):Void {
			boot();
		});
		Turbo.onSubmitStart(function(event):Void {
			var form = event.detail.formSubmission == null ? null : event.detail.formSubmission.formElement;
			captureTodoSubmit(form == null ? event.target : form);
		});
		Turbo.onSubmitEnd(function(event):Void {
			var form = event.detail.formSubmission == null ? null : event.detail.formSubmission.formElement;
			announceTodoSubmit(form == null ? event.target : form, event.detail.success);
			announceSessionSubmit(form == null ? event.target : form, event.detail.success);
			announceChatSubmit(form == null ? event.target : form, event.detail.success);
		});
		Turbo.onBeforeFetchRequest(function(event):Void {
			Turbo.addFetchRequestHeader(event, "X-RailsHx-Client", "todoapp");
		});
	}

	static function boot():Void {
		bindTodoForm();
		bindSessionForms();
		bindChatForms();
		bindScrollLinks();
		announceCompletedCreate();
		announceSessionChange();
		announceChatChange();
	}

	static function bindTodoForm():Void {
		var form = Browser.document.querySelector(TodoHooks.classSelector(TodoHooks.formClass));
		if (form == null || form.getAttribute(TodoHooks.boundAttr) == "true") {
			return;
		}
		form.setAttribute(TodoHooks.boundAttr, "true");
		form.addEventListener("submit", function(event:Event):Void {
			captureTodoSubmit(event.target);
		});
	}

	static function captureTodoSubmit(target:Null<EventTarget>):Void {
		var form = elementTarget(target);
		if (form == null || !form.classList.contains(TodoHooks.formClass)) {
			return;
		}
		try {
			Browser.window.sessionStorage.setItem(TodoHooks.submitStorageKey, "1");
			Browser.window.sessionStorage.setItem(TodoHooks.submitScrollStorageKey, Std.string(currentScrollY()));
		} catch (_:js.lib.Error) {}
	}

	static function bindScrollLinks():Void {
		var links = Browser.document.querySelectorAll(TodoHooks.attrSelector(TodoHooks.scrollAttr));
		for (i in 0...links.length) {
			var link = Std.downcast(links.item(i), Element);
			if (link == null || link.getAttribute(TodoHooks.boundAttr) == "true") {
				continue;
			}
			link.setAttribute(TodoHooks.boundAttr, "true");
			link.addEventListener("click", function(event:Event):Void {
				var href = link.getAttribute("href");
				if (href == null || href.charAt(0) != "#") {
					return;
				}
				var target = Browser.document.querySelector(href);
				if (target == null) {
					return;
				}
				event.preventDefault();
				focusAndScroll(target);
			});
		}
	}

	static function bindSessionForms():Void {
		var forms = Browser.document.querySelectorAll(TodoHooks.attrSelector(TodoHooks.sessionAttr));
		for (i in 0...forms.length) {
			var form = Std.downcast(forms.item(i), Element);
			if (form == null || form.getAttribute(TodoHooks.boundAttr) == "true") {
				continue;
			}
			form.setAttribute(TodoHooks.boundAttr, "true");
			form.addEventListener("submit", function(_:Event):Void {
				try {
					Browser.window.sessionStorage.setItem(TodoHooks.sessionStorageKey, "1");
				} catch (_:js.lib.Error) {}
			});
		}
	}

	static function bindChatForms():Void {
		var forms = Browser.document.querySelectorAll(TodoHooks.classSelector(TodoHooks.chatFormClass));
		for (i in 0...forms.length) {
			var form = Std.downcast(forms.item(i), Element);
			if (form == null || form.getAttribute(TodoHooks.boundAttr) == "true") {
				continue;
			}
			form.setAttribute(TodoHooks.boundAttr, "true");
			form.addEventListener("submit", function(_:Event):Void {
				try {
					Browser.window.sessionStorage.setItem(TodoHooks.chatStorageKey, "1");
				} catch (_:js.lib.Error) {}
			});
			TextAreaComposer.bindEnterSubmit(form);
		}
	}

	static function announceSessionSubmit(target:Null<EventTarget>, success:Null<Bool>):Void {
		var form = elementTarget(target);
		if (form == null || form.getAttribute(TodoHooks.sessionAttr) != "true" || success == false) {
			return;
		}
		announceSessionChangeNow();
	}

	static function announceTodoSubmit(target:Null<EventTarget>, success:Null<Bool>):Void {
		var form = elementTarget(target);
		if (form == null || !form.classList.contains(TodoHooks.formClass)) {
			return;
		}
		if (success == false) {
			// Rails answered 422 and Turbo rendered the form again with its
			// errors. Drop the flags that `captureTodoSubmit` stored, so the next
			// page load does not announce a task that was never added.
			forgetTodoSubmit();
			return;
		}
		announceCompletedCreateNow();
	}

	static function forgetTodoSubmit():Void {
		try {
			Browser.window.sessionStorage.removeItem(TodoHooks.submitStorageKey);
			Browser.window.sessionStorage.removeItem(TodoHooks.submitScrollStorageKey);
		} catch (_:js.lib.Error) {}
	}

	static function announceChatSubmit(target:Null<EventTarget>, success:Null<Bool>):Void {
		var form = elementTarget(target);
		if (form == null || !form.classList.contains(TodoHooks.chatFormClass) || success == false) {
			return;
		}
		TextAreaComposer.clear(form);
		announceChatChangeNow();
	}

	static function announceCompletedCreate():Void {
		var shouldAnnounce = false;
		var savedScrollY:Null<Float> = null;
		try {
			shouldAnnounce = Browser.window.sessionStorage.getItem(TodoHooks.submitStorageKey) == "1";
			savedScrollY = Std.parseFloat(Browser.window.sessionStorage.getItem(TodoHooks.submitScrollStorageKey));
			Browser.window.sessionStorage.removeItem(TodoHooks.submitStorageKey);
			Browser.window.sessionStorage.removeItem(TodoHooks.submitScrollStorageKey);
		} catch (_:js.lib.Error) {}
		if (!shouldAnnounce) {
			return;
		}

		if (savedScrollY != null && !Math.isNaN(savedScrollY)) {
			restoreScroll(savedScrollY);
		}
		announceCompletedCreateNow();
	}

	static function announceCompletedCreateNow():Void {
		var flash = Browser.document.querySelector(TodoHooks.attrSelector(TodoHooks.flashAttr));
		if (flash != null) {
			flash.textContent = "Task added to open work";
			flash.removeAttribute("hidden");
			hideAfterDelay(flash, 2200);
		}
	}

	static function announceSessionChange():Void {
		var shouldAnnounce = false;
		try {
			shouldAnnounce = Browser.window.sessionStorage.getItem(TodoHooks.sessionStorageKey) == "1";
			Browser.window.sessionStorage.removeItem(TodoHooks.sessionStorageKey);
		} catch (_:js.lib.Error) {}
		if (!shouldAnnounce) {
			return;
		}
		announceSessionChangeNow();
	}

	static function announceSessionChangeNow():Void {
		var flash = Browser.document.querySelector(TodoHooks.attrSelector(TodoHooks.flashAttr));
		if (flash != null) {
			flash.textContent = "Session updated";
			flash.removeAttribute("hidden");
			hideAfterDelay(flash, 2200);
		}
	}

	static function announceChatChange():Void {
		var shouldAnnounce = false;
		try {
			shouldAnnounce = Browser.window.sessionStorage.getItem(TodoHooks.chatStorageKey) == "1";
			Browser.window.sessionStorage.removeItem(TodoHooks.chatStorageKey);
		} catch (_:js.lib.Error) {}
		if (!shouldAnnounce) {
			return;
		}
		announceChatChangeNow();
	}

	static function announceChatChangeNow():Void {
		var flash = Browser.document.querySelector(TodoHooks.attrSelector(TodoHooks.flashAttr));
		if (flash != null) {
			flash.textContent = "Room note posted";
			flash.removeAttribute("hidden");
			hideAfterDelay(flash, 2200);
		}
		var panel = Browser.document.querySelector(TodoHooks.idSelector(TodoHooks.chatPanelId));
		if (panel != null) {
			panel.classList.add("is-warm");
			removeClassAfterDelay(panel, "is-warm", 900);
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

	static function focusAndScroll(target:Element):Void {
		try {
			target.focus();
		} catch (_:js.lib.Error) {}
		target.scrollIntoView({behavior: ScrollBehavior.SMOOTH, block: ScrollLogicalPosition.START});
	}

	static function elementTarget(target:Null<EventTarget>):Null<Element> {
		return Std.downcast(target, Element);
	}

	static function currentScrollY():Float {
		return Browser.window.scrollY;
	}

	static function restoreScroll(scrollY:Float):Void {
		Browser.window.scrollTo(0, scrollY);
	}
}
