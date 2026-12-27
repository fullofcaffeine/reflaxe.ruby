package rails.turbo;

import js.html.Element;

/**
	`turbo:frame-render` has only `fetchResponse`. `turbo:before-frame-render`
	has the other fields. A handler may write its own function to `render`.
**/
typedef TurboFrameRenderDetail = {
	var ?fetchResponse:TurboFetchResponse;
	var ?newFrame:Element;
	var ?render:(currentElement:Element, newElement:Element) -> Void;
	var ?renderMethod:String;

	/** Continues the render that `preventDefault()` stopped. **/
	var ?resume:Void->Void;
}
