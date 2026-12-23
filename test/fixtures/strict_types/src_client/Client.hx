import js.Browser;

// Browser code of an application. See `src_haxe/Main.hx` for the markers.
class Client {
	static function main():Void {
		var height:Float = js.Syntax.code("window.innerHeight"); // error: js.Syntax.code writes JavaScript
		js.Syntax.code("alert({0})", height); // error: js.Syntax.code writes JavaScript
		var button:js.html.ButtonElement = cast Browser.document.querySelector("button"); // error: This cast is not checked
		var checked = Std.downcast(Browser.document.querySelector("button"), js.html.ButtonElement);
		// A typed browser API is no finding, although its extern says Dynamic in places.
		Browser.window.addEventListener("click", (event:js.html.Event) -> event.preventDefault());
		Browser.console.log(button, checked);
		Browser.window.fetch("/").then(response -> response.text()).then(text -> Browser.console.log(text));
		Browser.window.fetch("/").then(response -> response.json()) // error: This value has the type js.lib.Promise<Dynamic>
			.then(data -> Browser.console.log(data.name));
	}
}
