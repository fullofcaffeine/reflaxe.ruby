package channels;

import rails.action_cable.Channel;

typedef TodosParams = {
	var listId:String;
}

typedef TodosPayload = {
	var title:String;
}

@:railsChannel
class TodosChannel extends Channel<TodosParams, TodosPayload> {
	public function subscribed():Void {}
}
