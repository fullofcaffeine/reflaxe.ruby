package rails.routing;

/**
	The value of a required segment of the current route, such as `:id` in
	`/todos/:id`. `params().route("id")` returns it.

	It is the text from the URL, so it converts to `String` and not to `Int`.
	`Todo.find(...)` takes it for a key of any type, and Rails converts it as in
	`Todo.find(params[:id])`: a value that names no record raises
	`ActiveRecord::RecordNotFound`, which Rails answers with 404.

	Generated Ruby has only the `String`.
**/
abstract PathParam(String) to String {}
