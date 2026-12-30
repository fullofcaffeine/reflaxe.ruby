# RailsHx JSON API Guide

A JSON response is a Haxe typedef. The typedef is the list of the fields that the
client gets, and a client in Haxe reads the response with the same typedef. The
[body of a request](#a-request-body) can have a typedef too.

## A Record

```haxe
// shared/TodoJson.hx: no Rails in it, so a browser can use it.
typedef TodoJson = {
	var id:Int;
	var title:String;
	var ?dueOn:String;
	var user:{name:String};
}
```

```haxe
import rails.macros.ControllerDsl.*;

public function show():Void {
	var todo = Todo.find(params().route("id"));
	render({json: asJson(todo, TodoJson)});
}

public function index():Void {
	render({json: asJson(Todo.incomplete(), TodoJson)});
}
```

```ruby
def show()
  todo = Todo.find(self.params()[:id])
  self.render(json: {"id" => todo.id, "title" => todo.title, "dueOn" => todo.due_on&.iso8601, "user" => {"name" => todo.user.name}})
end

def index()
  self.render(json: Todo.incomplete().includes(:user).map { |todo| {"id" => todo.id, "title" => todo.title, "dueOn" => todo.due_on&.iso8601, "user" => {"name" => todo.user.name}} })
end
```

There is no serializer class and no code at runtime other than this.

What plain Rails does not give you:

- **No column by accident.** `render json: todo` sends every column, also the ones of a
  later migration. Here a column reaches the client only when the typedef names it.
- **Names are checked.** `render json: todo, only: [:titel]` sends `{}` and says nothing.
  Here a wrong name, a wrong type, and a missing `null` do not compile.
- **No query for each row.** `asJson` reads the associations from the typedef and adds
  `includes` for them.
- **Values have their type.** Rails sends a `decimal` column as the text `"10.1"`. When
  the typedef says `Float`, the client gets the number `10.1`.

### What A Field Can Be

| Field of the typedef | Value |
| --- | --- |
| The name of a column | The column. |
| `String`, for a `ruby.Date` or `TimeWithZone` column | ISO 8601, the text that Rails sends: `2026-01-02`, `2026-01-02T03:04:05.000Z`. |
| `Float`, for a `decimal` column | A number. |
| The name of a public method of the model without arguments | Its result: `priorityLabel:String`. |
| A structure, for `belongsTo` or `hasOne` | The fields of that record, or null. |
| `Array` of a structure, for `hasMany` | One structure for each record. |

The JSON has the names of the typedef. For an API with Ruby names, write `due_on` in
the typedef: it also finds the column `dueOn`.

### A Wrong Field

The compiler checks each field:

<!-- error: json-field -->
```text
[RHX2072] ProjectJson.budgett: Project has no column, association or method "budgett". Did you mean "budget"?
```

A field must allow null (`var ?dueOn:String`) when its column, method or association does.

### Lists And Pages

`asJson` takes a record, a relation, or an array of records. It does not take an array
when the typedef has an association, because the records of an array would each run a
query. Give it the relation, without `toArray()`.

For a page of records, give `jsonPage` an ordered relation. End the order with a
unique column so that two records with the same title keep their places.

```haxe
var todos = Todo.incomplete().order(Todo.f.title.asc()).order(Todo.f.id.asc());
render({json: jsonPage(todos, TodoJson, {page: params().get("page"), perPage: 20})});
```

The client and the controller share `rails.action_controller.JsonPage<TodoJson>`.
It has `items:Array<TodoJson>`, `page:Int`, `perPage:Int` and `hasNext:Bool`.
For example, a [JsonApi](#the-client) method can return
`JsonPage<TodoJson>` and take `?page:Int`.

Choose a small, fixed `perPage` in the controller. A missing page means page
one. Send a positive decimal number without a sign, spaces or leading zeros.
An invalid value or an offset beyond the Haxe `Int` range raises `BadRequest`
(HTTP 400). A page past the end has empty `items` and `hasNext` is false.

The query replaces any previous `limit` and `offset`. It loads at most one
extra record to set `hasNext`, drops it before mapping the fields and uses the
same association loading as `asJson`. It does not count the whole relation.
Rows can move between requests when data changes. For a custom response with
a total, put `asJson` and a separate `count()` in your own structure.

For a value that is not on the model, write the structure by hand:

```haxe
var rows:Array<BoardRow> = [for (board in boards) {title: board.title, openCount: counts[board.id]}];
render({json: rows});
```

By hand, a `decimal` column stays the text that Rails makes of it. Only `asJson` knows
the column.

## Other Values

`render({json: value})` checks the type of any value. These arrive as Haxe has them:
structures, `String`, numbers, `Bool`, `Array`, `haxe.DynamicAccess`, enum abstracts, and
null. `ruby.Date` and `TimeWithZone` arrive as ISO 8601 text.

These compile with a warning, because the client gets something else:

| Value | The client gets | Write |
| --- | --- | --- |
| A model or a relation (`RHX2070`) | Every column, also `password_digest` | `asJson(user, UserJson)` |
| `Map` (`RHX2071`) | `{"data":{...}}` | `haxe.DynamicAccess` |
| An enum | `{"__hx_tag":"Open",...}` | An enum abstract over `String` |
| A Haxe `Date` | `{"native_time":...}` | `ruby.Date`, `TimeWithZone`, or a `String` |
| `haxe.io.Bytes`, `haxe.Int64` | The parts of the object | A `String` |
| A class instance | Ruby names: `open_count` for `openCount` | A structure |
| A function | `{}` | Its result |
| A text in the code, such as `"saved"` | `saved`, which is not JSON | `{message: "saved"}` |

`-D reflaxe_ruby_strict_json` makes the warnings errors, and also refuses `Dynamic` and a
type parameter. We recommend it for a new API.

A class or a model with a method `asJson` or `serializableHash` gives no warning. Rails
calls that method, so the author decides what the client gets. Devise adds such a method
in Ruby, which Haxe does not see: it removes `encrypted_password`, and the warning still
comes.

A method of your own that takes any payload declares it as `RenderJson`. Haxe then
checks the value of each call:

```haxe
function respond(body:RenderJson, status:Status):Void {
	render({json: body, status: status});
}
```

Rails sends a `String` as it is, because it expects JSON text. `render({json: "saved"})`
is not JSON. Write `render({json: {message: "saved"}})`.

## A Request Body

`jsonBody` reads the JSON body of a request as a value of a typedef. It is for a body
that is not the columns of one model. For those, use `permit`
([Strong Params](railshx-controller-guide.md#strong-params)).

```haxe
// shared/OrderRequest.hx: the browser can send the same type.
typedef OrderRequest = {
	var customer:String;
	var lines:Array<{sku:String, count:Int}>;
	var ?note:String;
}
```

```haxe
public function create():Void {
	var order = jsonBody(OrderRequest);
	for (line in order.lines) {
		reserve(line.sku, line.count);
	}
	head(Status.created);
}
```

In plain Rails, `params[:lines][0][:count]` can be a number, a text, a list, or missing,
and the action fails later or saves a wrong value. Here each value has its type when the
action uses it. For another body, `jsonBody` throws `BadRequest`, and Rails answers with
the status 400. The message names the place and never has the value, because a body can
hold a password:

```text
lines[1].count must be a whole number
```

Rails does not send this message in production. To send it, write a handler:

```haxe
static final lifecycle = {
	rescueFrom(BadRequest, wrongBody);
}

function wrongBody(error:BadRequest):Void {
	render({json: {error: error.message()}, status: Status.badRequest});
}
```

- `?note:String` allows null and a missing key. Each other field must be there.
- A key that the typedef does not have is ignored, so a request cannot add a value that
  you did not name.
- `Int` takes `2` and `2.0`, and not `"2"`. An enum abstract takes only its own values.
- A field can be a structure, `String`, a number, `Bool`, an enum abstract, `Array`, or
  `haxe.DynamicAccess`. Another type does not compile (`RHX2073`). Send a date as a
  `String`, and convert it in the action.
- A list is a body too, with `typedef Lines = Array<OrderLine>`, and so is one value. Rails removes each null
  from a list.
- Only a body with a JSON content type counts. A form gives `BadRequest`, also when all
  its fields are texts, because another site can send a form with the cookies of the user.
- You get what the client sent. `params` can also have a copy of the body under the name
  of the controller (`wrap_parameters` of Rails), and `jsonBody` does not read that copy.

The type says nothing about the rules of your app. Check a limit, or the owner of a
record, in the action or the model.

## Errors And Statuses

```haxe
typedef ErrorsJson = {errors:Array<String>};

if (!todo.save()) {
	var body:ErrorsJson = {errors: errors(todo).fullMessages()};
	render({json: body, status: Status.unprocessableEntity});
	return;
}
head(Status.noContent);
```

```ruby
if (!todo.save())
  body = {"errors" => todo.errors.full_messages()}
  self.render(json: body, status: :unprocessable_entity)
  return
end
self.head(:no_content)
```

`errors` comes from `import rails.active_record.ModelErrors.errors;`.

## The Client

Declare the requests of the browser once, in a class that both builds have:

```haxe
// shared/TodoApi.hx
import rails.routing.JsonApi;

class TodoApi implements JsonApi {
	@:get("/todos.json")
	static function index(?page:Int):Array<TodoJson>;

	@:get("/todos/:id.json")
	static function show(id:Int):TodoJson;

	@:post("/orders")
	static function order(order:OrderRequest):OrderReceipt;

	@:delete("/todos/:id.json")
	static function remove(id:Int):Void;
}
```

The browser calls a function and gets a `Promise` of its result:

```haxe
TodoApi.index(2).then(todos -> {
	for (todo in todos) {
		trace(todo.title);
	}
});
```

- An argument with the name of a segment fills it: `projectId` fills `:project_id`.
- The other arguments of `@:get` and `@:delete` are the query. A null value is left out.
- `@:post`, `@:put` and `@:patch` take one more argument, the body. It is sent as JSON.
- The result is a type that JSON can hold, or `Void` for `head(Status.noContent)`.
- Each request that is no GET sends the CSRF token of the page. The layout needs
  `csrf_meta_tags`, as for Turbo.
- For a status that is no success, the promise fails with a `rails.routing.JsonFailure`,
  which has the `status` and the `response`.
- The Ruby build must see the class. `AppSources.include` does this for `src/shared`.

### A Wrong Request

With `fetch("/todos.json")`, a changed route gives a 404 in the browser, and a changed
field gives `undefined`. Here the Ruby build finds both. It compares each function with
the routes, the value that the action renders, and the type that the action reads with
`jsonBody`:

<!-- error: json-api json-api-type -->
```text
[RHX2075] ProjectApi.order: no route of the app answers POST /order.
[RHX2075] projects#show renders shared.ProjectJson, and ProjectApi.show gives the client shared.StepJson. Give both the type shared.StepJson.
```

The Ruby build checks the type passed to `jsonBody` even when the whole request is
an array or a scalar. For example, a client that sends an `Int` to an action that
reads `jsonBody(String)` gets RHX2075.

The check follows direct calls to helpers on the same controller. It compares
`render({json: ...})` with the client result when the status is omitted or known
to be successful. A helper can pass its `RenderJson` and `Status` arguments straight
through. The check skips reassigned arguments, unknown statuses and error responses.
It cannot follow a callback passed by name or a call on another object.

The build skips missing routes below the path of an engine or of `devise_for`, or in
an app with a raw route line. The browser does not check the text of an answer, so a
page that was open during a deploy can still get a new shape.

For a server of someone else, use `window.fetch` and check the fields yourself.

A typedef for both sides has no `ruby.Date` and no model in it. Use `String` for a date.

## Limits

There is no typed form for cursor pagination, JSON:API links, `jbuilder`, or a cache of each row
(`Rails.cache` can hold the structures; see the [Cache Guide](railshx-cache-guide.md)).
`asJson` reads whole rows. It does not add `select`, because a method of the model can
use another column. A method that runs a query, such as a `count`, still runs it for
each row.
