package rails.action_cable;

/**
	Nominal handle for Rails' browser-side ActionCable consumer.

	Canonical Haxe-owned channel code subscribes through the generated
	`MyChannel.client` reference. The string-based methods remain explicit
	compatibility and Rails-owned-channel interop seams.
**/
class Consumer {
	/** The object of the ActionCable client that opens subscriptions. **/
	@:noCompletion
	var subscriptions(default, never):ConsumerSubscriptions;

	public static function create(?url:String):Consumer {
		return url == null ? ActionCableRuntime.createConsumer() : ActionCableRuntime.createConsumer(url);
	}

	@:deprecated("Use MyChannel.client.subscribe(...) for @:railsChannel classes or subscribeExternal(...) for Rails-owned channels.")
	public static function subscribe<TParams, TPayload>(consumer:Consumer, channel:String, params:TParams,
			callbacks:SubscriptionCallbacks<TPayload>):Subscription<TPayload> {
		return subscribeExternal(consumer, channel, params, callbacks);
	}

	/**
		Subscribe to a Rails-owned or otherwise external channel whose class is not
		available as an `@:railsChannel` Haxe contract. The caller owns the checked
		channel name and the two generic shapes at this deliberate interop boundary.
	**/
	public static function subscribeExternal<TParams, TPayload>(consumer:Consumer, channel:String, params:TParams,
			callbacks:SubscriptionCallbacks<TPayload>):Subscription<TPayload> {
		return connect(consumer, channel, params, callbacks);
	}

	/** ActionCable identifies a subscription by one object with the channel name and the params. **/
	@:allow(rails.action_cable.ChannelRef)
	static inline function connect<TParams, TPayload>(consumer:Consumer, channel:String, params:TParams,
			callbacks:SubscriptionCallbacks<TPayload>):Subscription<TPayload> {
		return consumer.subscriptions.create(SubscriptionIdentifier.assign({channel: channel}, params), callbacks);
	}
}

// The part of the `@rails/actioncable` client that this class uses. The page
// provides the global `ActionCable`, or `-D reflaxe_ruby_actioncable_import`
// makes the compiled module import the client.
#if reflaxe_ruby_actioncable_import
@:jsRequire("@rails/actioncable")
#else
@:native("ActionCable")
#end
private extern class ActionCableRuntime {
	static function createConsumer(?url:String):Consumer;
}

private extern class ConsumerSubscriptions {
	function create<TParams, TPayload>(identifier:SubscriptionIdentifier<TParams>, callbacks:SubscriptionCallbacks<TPayload>):Subscription<TPayload>;
}

@:native("Object")
private extern class SubscriptionIdentifier<TParams> {
	/** Copies the params into the object that has the channel name. **/
	static function assign<TParams>(channel:{channel:String}, params:TParams):SubscriptionIdentifier<TParams>;
}
