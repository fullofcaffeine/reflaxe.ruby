package rails.turbo;

import haxe.DynamicAccess;
import js.Browser;
import js.Syntax;
import js.html.Document;
import js.html.Element;
import js.html.Event;
import js.lib.Promise;
import rails.turbo.TurboGlobal.TurboWindow;

class Turbo {
	public static function on(event:TurboEvent, handler:Event->Void, ?document:Document):Void {
		listen(document).addEventListener(event, handler);
	}

	public static function onTyped<TDetail>(event:TurboEvent, handler:TurboTypedEvent<TDetail>->Void, ?document:Document):Void {
		listen(document).addEventListener(event, function(event:TurboTypedEvent<TDetail>):Void {
			handler(event);
		});
	}

	public static function onLoad(handler:Event->Void):Void {
		on(Load, handler);
	}

	public static function onBeforeVisit(handler:TurboTypedEvent<TurboVisitDetail>->Void):Void {
		onTyped(BeforeVisit, handler);
	}

	public static function onVisit(handler:TurboTypedEvent<TurboVisitDetail>->Void):Void {
		onTyped(Visit, handler);
	}

	public static function onBeforeRender(handler:TurboTypedEvent<TurboRenderDetail>->Void):Void {
		onTyped(BeforeRender, handler);
	}

	public static function onRender(handler:TurboTypedEvent<TurboRenderDetail>->Void):Void {
		onTyped(Render, handler);
	}

	public static function onBeforeFetchRequest(handler:TurboTypedEvent<TurboFetchRequestDetail>->Void):Void {
		onTyped(BeforeFetchRequest, handler);
	}

	public static function addFetchRequestHeader(event:TurboTypedEvent<TurboFetchRequestDetail>, name:String, value:String):Void {
		if (event.detail.fetchOptions != null) {
			// A new object, because another handler can hold the current one.
			var headers = HeaderObject.assign({}, event.detail.fetchOptions.headers);
			headers[name] = value;
			event.detail.fetchOptions.headers = headers;
		}
	}

	public static function onBeforeFetchResponse(handler:TurboTypedEvent<TurboFetchResponseDetail>->Void):Void {
		onTyped(BeforeFetchResponse, handler);
	}

	public static function onFrameLoad(handler:Event->Void):Void {
		on(FrameLoad, handler);
	}

	public static function onFrameRender(handler:TurboTypedEvent<TurboFrameRenderDetail>->Void):Void {
		onTyped(FrameRender, handler);
	}

	public static function onBeforeFrameRender(handler:TurboTypedEvent<TurboFrameRenderDetail>->Void):Void {
		onTyped(BeforeFrameRender, handler);
	}

	public static function onBeforeStreamRender(handler:TurboTypedEvent<TurboStreamRenderDetail>->Void):Void {
		onTyped(BeforeStreamRender, handler);
	}

	public static function onSubmitStart(handler:TurboSubmitEvent->Void):Void {
		Browser.document.addEventListener(TurboEvent.SubmitStart, function(event:TurboSubmitEvent):Void {
			handler(event);
		});
	}

	public static function onSubmitEnd(handler:TurboSubmitEvent->Void):Void {
		Browser.document.addEventListener(TurboEvent.SubmitEnd, function(event:TurboSubmitEvent):Void {
			handler(event);
		});
	}

	public static function visit(location:String, ?options:TurboVisitOptions):Void {
		if (!isAvailable()) {
			Browser.window.location.assign(location);
			return;
		}
		TurboWindow.current.visit(location, options == null ? {} : options);
	}

	public static function renderStreamMessage(html:String):Void {
		if (!isAvailable()) {
			return;
		}
		TurboWindow.current.renderStreamMessage(html);
	}

	/**
		Fetch a Rails Turbo Stream endpoint and hand the response back to Turbo.

		This keeps Haxe-authored client code on the Rails/Hotwire path: Rails
		renders `<turbo-stream>` markup, Turbo mutates the DOM, and Haxe only
		provides typed orchestration instead of building HTML nodes by hand.
		Genes lowers `@:async` plus `await(...)` to native ES async/await.
	**/
	public static function fetchStream(location:String):Promise<Bool> {
		return Browser.window.fetch(location, {headers: {Accept: "text/vnd.turbo-stream.html"}, credentials: SAME_ORIGIN}).then(response -> {
			if (!response.ok) {
				return Promise.resolve(false);
			}
			return response.text().then(html -> {
				var turbo = TurboWindow.current;
				if (turbo != null && Syntax.typeof(turbo.renderStreamMessage) == "function") {
					turbo.renderStreamMessage(html);
				}
				return true;
			});
		});
	}

	public static function stream(action:TurboStreamAction, target:String, ?template:String):String {
		if (action == Refresh) {
			return '<turbo-stream action="refresh"></turbo-stream>';
		}
		if (template == null) {
			template = "";
		}
		return '<turbo-stream action="${action}" target="${target}"><template>${template}</template></turbo-stream>';
	}

	public static function frameById(id:String, ?document:Document):Null<Element> {
		return (document == null ? Browser.document : document).getElementById(id);
	}

	public static function setFrameSrc(frame:Element, src:String):Void {
		frame.setAttribute("src", src);
	}

	public static function setFrameLoading(frame:Element, loading:TurboFrameLoading):Void {
		frame.setAttribute("loading", loading);
	}

	public static function setFrameTarget(frame:Element, target:TurboFrameTarget):Void {
		frame.setAttribute("target", target);
	}

	public static function reloadFrame(frame:Element):Void {
		// Turbo loads the frame again when `src` is written, also with the same value.
		var src = frame.getAttribute("src");
		if (src != null) {
			frame.setAttribute("src", src);
		}
	}

	public static function isAvailable():Bool {
		var turbo = TurboWindow.current;
		return turbo != null && Syntax.typeof(turbo.visit) == "function";
	}

	static inline function listen(document:Null<Document>):Document {
		return document == null ? Browser.document : document;
	}
}

// `js.lib.Object.assign` does not accept a `DynamicAccess`.

@:native("Object")
private extern class HeaderObject {
	/** Copies the headers of `source`, which can be null, into `target`. **/
	static function assign(target:DynamicAccess<String>, source:Null<DynamicAccess<String>>):DynamicAccess<String>;
}
