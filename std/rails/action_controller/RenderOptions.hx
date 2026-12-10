package rails.action_controller;

/**
	Keyword options of a controller `render(...)` call.

	The compiler lowers the object literal to Rails keyword arguments
	(`render(json: data, status: :created)`). Each field names what Rails
	accepts there:

	- `json`: any payload that Rails encodes with `to_json` (`RenderJson`);
	- `turboStream`: one `TurboStream` action or an array of them
	  (`TurboStreamBody`), from `TurboStreams.*`;
	- `layout`: a typed `Layout`, a layout name, or a `Bool` (`RenderLayout`);
	- `locals`: the locals hash of a `template` render (`RenderLocals`). Typed
	  renders go through `ViewMacro.renderTemplate*`, which checks the locals
	  against `Template<TLocals>`;
	- `status`: a typed `Status` token.
**/
typedef RenderOptions = {
	@:optional var json:RenderJson;
	@:optional var plain:String;
	@:optional var html:String;
	@:optional var turboStream:TurboStreamBody;
	@:optional var template:String;
	@:optional var locals:RenderLocals;
	@:optional var layout:RenderLayout;
	@:optional var status:Status;
}
