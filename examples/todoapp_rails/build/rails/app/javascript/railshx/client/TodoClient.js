import {TodoRules} from "railshx/shared/TodoRules"
import {TodoApi} from "railshx/shared/TodoApi"
import {Async} from "railshx/reflaxe/js/Async"
import {Turbo} from "railshx/rails/turbo/Turbo"
import {TextAreaComposer} from "railshx/rails/hotwire/TextAreaComposer"
import {Exception} from "railshx/haxe/Exception"
import {Register} from "railshx/genes/Register"
import {Std} from "railshx/Std"

export const TodoClient = Register.global("$hxClasses")["client.TodoClient"] = 
class TodoClient {
	static main() {
		TodoClient.boot();
		Turbo.onLoad(function (_) {
			TodoClient.boot();
		});
		Turbo.onSubmitStart(function (event) {
			TodoClient.captureTodoSubmit(TodoClient.submittedForm(event));
			TodoClient.endDraft(TodoClient.submittedForm(event));
		});
		Turbo.onSubmitEnd(function (event) {
			TodoClient.announceSubmit(TodoClient.submittedForm(event), event.detail.success);
		});
		Turbo.onBeforeFetchRequest(function (event) {
			Turbo.addFetchRequestHeader(event, "X-RailsHx-Client", "todoapp");
		});
		window.document.addEventListener("input", TodoClient.checkTitle);
		window.document.addEventListener("input", TodoClient.keepDraft);
	}
	static boot() {
		TodoClient.bindEach("." + "todo-form", function (form) {
			form.addEventListener("submit", function () {
				TodoClient.captureTodoSubmit(form);
			});
		});
		TodoClient.bindEach("[" + "data-railshx-session" + "]", function (form) {
			form.addEventListener("submit", function () {
				TodoClient.store("railshx.todo.session_changed", "1");
			});
		});
		TodoClient.bindEach("." + "chat-form", function (form) {
			form.addEventListener("submit", function () {
				TodoClient.store("railshx.todo.chat_posted", "1");
			});
			TextAreaComposer.bindEnterSubmit(form);
		});
		TodoClient.bindEach("[" + "data-railshx-scroll" + "]", function (link) {
			link.addEventListener("click", function (event) {
				TodoClient.scrollToTarget(link, event);
			});
		});
		TodoClient.announceLastPage();
	}
	static checkTitle(event) {
		let value = event.target;
		let input = (((value) instanceof HTMLInputElement)) ? value : null;
		if (input != null && input.id == "todo_title") {
			let problem = TodoRules.titleProblem(input.value);
			input.setCustomValidity((problem == null) ? "" : "Title " + problem);
		};
	}
	static keepDraft(event) {
		let value = event.target;
		let field = (((value) instanceof HTMLElement)) ? value : null;
		let form = (field == null) ? null : field.closest("form");
		if (form != null) {
			form.setAttribute("data-turbo-permanent", "");
		};
	}
	static endDraft(form) {
		if (form != null) {
			form.removeAttribute("data-turbo-permanent");
		};
	}
	static captureTodoSubmit(form) {
		if (form != null && form.classList.contains("todo-form")) {
			TodoClient.store("railshx.todo.just_added", "1");
			TodoClient.store("railshx.todo.submit_scroll_y", Std.string(window.scrollY));
		};
	}
	static announceSubmit(form, success) {
		if (form == null) {
			return;
		};
		if (success == false) {
			TodoClient.take("railshx.todo.just_added");
			TodoClient.take("railshx.todo.submit_scroll_y");
		} else if (form.classList.contains("todo-form")) {
			TodoClient.announceTask();
		} else if (form.getAttribute("data-railshx-session") == "true") {
			TodoClient.flash("Session updated");
		} else if (form.classList.contains("chat-form")) {
			TextAreaComposer.clear(form);
			TodoClient.announceChat();
		};
	}
	static announceLastPage() {
		let scroll = TodoClient.take("railshx.todo.submit_scroll_y");
		if (TodoClient.take("railshx.todo.just_added") != null) {
			if (scroll != null) {
				window.scrollTo(0, parseFloat(scroll));
			};
			TodoClient.announceTask();
		};
		if (TodoClient.take("railshx.todo.session_changed") != null) {
			TodoClient.flash("Session updated");
		};
		if (TodoClient.take("railshx.todo.chat_posted") != null) {
			TodoClient.announceChat();
		};
	}
	static announceTask() {
		TodoClient.flash("Task added to open work");
		TodoApi.open().then(function (todos) {
			TodoClient.flash("Task added. Open tasks: " + todos.length);
		});
	}
	static announceChat() {
		TodoClient.flash("Room note posted");
		let panel = window.document.querySelector("#" + "railshx-chat-panel");
		if (panel != null) {
			panel.classList.add("is-warm");
			TodoClient.removeClassAfterDelay(panel, "is-warm", 900);
		};
	}
	static flash(message) {
		let flash = window.document.querySelector("[" + "data-railshx-flash" + "]");
		if (flash != null) {
			flash.textContent = message;
			flash.removeAttribute("hidden");
			TodoClient.hideAfterDelay(flash, 2200);
		};
	}
	static scrollToTarget(link, event) {
		let href = link.getAttribute("href");
		let target = (href == null || href.charAt(0) != "#") ? null : window.document.querySelector(href);
		if (target != null) {
			event.preventDefault();
			target.focus();
			target.scrollIntoView({"behavior": "smooth", "block": "start"});
		};
	}
	static async hideAfterDelay(element, milliseconds) {
		await Async.delay(milliseconds);
		element.setAttribute("hidden", "hidden");
	}
	static async removeClassAfterDelay(element, className, milliseconds) {
		await Async.delay(milliseconds);
		element.classList.remove(className);
	}
	static bindEach(selector, bind) {
		let elements = window.document.querySelectorAll(selector);
		let _g = 0;
		let _g1 = elements.length;
		while (_g < _g1) {
			let i = _g++;
			let value = elements.item(i);
			let element = (((value) instanceof HTMLElement)) ? value : null;
			if (element != null && element.getAttribute("data-railshx-bound") != "true") {
				element.setAttribute("data-railshx-bound", "true");
				bind(element);
			};
		};
	}
	static submittedForm(event) {
		let submission = event.detail.formSubmission;
		let form = (submission == null) ? null : submission.formElement;
		let value = (form == null) ? event.target : form;
		if (((value) instanceof HTMLElement)) {
			return value;
		} else {
			return null;
		};
	}
	static store(key, value) {
		try {
			window.sessionStorage.setItem(key, value);
		}catch (_g) {
			if (!((Exception.caught(_g).unwrap()) instanceof Error)) {
				throw _g;
			};
		};
	}
	static take(key) {
		try {
			let value = window.sessionStorage.getItem(key);
			window.sessionStorage.removeItem(key);
			return value;
		}catch (_g) {
			if (((Exception.caught(_g).unwrap()) instanceof Error)) {
				return null;
			} else {
				throw _g;
			};
		};
	}
	static get __name__() {
		return "client.TodoClient"
	}
	get __class__() {
		return TodoClient
	}
}


//# sourceMappingURL=TodoClient.js.map