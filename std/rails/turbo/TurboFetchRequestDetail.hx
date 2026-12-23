package rails.turbo;

/** The detail of `turbo:before-fetch-request`, from the class `FetchRequest` of Turbo 8.0.23. **/
typedef TurboFetchRequestDetail = {
	var ?url:TurboUrl;
	var ?fetchOptions:TurboFetchOptions;

	/** Starts the request that `preventDefault()` stopped. **/
	var ?resume:Void->Void;
}
