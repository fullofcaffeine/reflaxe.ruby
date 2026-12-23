package rails.action_cable;

/**
	Opaque facade over the JavaScript ActionCable subscription handle.

	The underlying Rails object is still the normal value returned by
	`consumer.subscriptions.create(...)`. App code receives it from a generated
	`MyChannel.client` reference or the explicit `Consumer.subscribeExternal(...)`
	interop seam, then calls typed methods on this abstract.

	`from Dynamic` and `to Dynamic` stay for code that moves the handle through its
	own Rails client code.
**/
abstract Subscription<TPayload>(SubscriptionHandle) from Dynamic to Dynamic {
	public inline function perform<TData>(action:Action<TData>, data:TData):Void {
		this.perform(action, data);
	}

	public inline function performUnchecked(action:String, ?data:Dynamic):Void {
		if (data == null) {
			this.perform(action);
		} else {
			this.perform(action, data);
		}
	}

	public inline function unsubscribe():Void {
		this.unsubscribe();
	}
}

/** The methods of the class `Subscription` in the `@rails/actioncable` client. **/
private extern class SubscriptionHandle {
	@:overload(function(action:String):Void {})
	function perform<TData>(action:String, data:TData):Void;
	function unsubscribe():Void;
}
