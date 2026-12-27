package rails.turbo;

import js.html.EventTarget;

typedef TurboSubmitEvent = {
	var target:EventTarget;
	// `success` and `fetchResponse` exist only at `turbo:submit-end`. A request
	// that got no answer has `error` in place of `fetchResponse`.
	var detail:{
		var ?formSubmission:TurboFormSubmission;
		var ?success:Bool;
		var ?fetchResponse:TurboFetchResponse;
		var ?error:js.lib.Error;
	};
}
