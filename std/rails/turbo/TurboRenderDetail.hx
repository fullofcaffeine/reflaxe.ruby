package rails.turbo;

import js.html.Element;

/**
	`turbo:render` has only `renderMethod` (`replace` or `morph`).
	`turbo:before-render` has all the fields. A handler may write its own
	function to `render`.
**/
typedef TurboRenderDetail = {
	var ?newBody:Element;
	var ?render:(currentElement:Element, newElement:Element) -> Void;
	var ?renderMethod:String;
	var ?resume:Void->Void;
}
