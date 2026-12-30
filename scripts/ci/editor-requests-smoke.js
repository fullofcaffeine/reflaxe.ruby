#!/usr/bin/env node
"use strict";

// Sends the requests of an editor to the real todoapp and to a new starter app,
// for the server build and for the browser build.
//
// Haxe answers an editor with a compile that types only a part of the program.
// The build macros of the app run in it too, and an error of one macro ends
// every request in every file. An ordinary compile does not show that. The rule
// for macros is in "Macro Diagnostics" of `std/AGENTS.md`.
//
// `npm run test:warm-server-parity -- --only editor` tests the positions in markup.
//
// For one build, and for the requests with a text in their label:
//   node scripts/ci/editor-requests-smoke.js "todoapp server" "an attribute"

const { cpSync, mkdirSync, readFileSync, rmSync, writeFileSync } = require("node:fs");
const net = require("node:net");
const { join, resolve } = require("node:path");
const { startOwnServer, stopServers } = require("./lib/haxe-server");
const { compilerArgs, createStarterApp, starterServerArgs } = require("./lib/starter-app");
const { todoappSourcesArgs } = require("../rails/lib/todoapp-sources");

const root = resolve(__dirname, "..", "..");
const work = join(root, "test", ".generated", "editor_requests", `run-${process.pid}`);
const todoapp = join(work, "todoapp");
const starter = join(work, "starter");

const builds = {
  "todoapp server": {
    src: todoapp,
    cwd: root,
    args: () => [
      ...["-D", `ruby_output=${join(work, "todoapp_out")}`, "-D", "reflaxe_runtime", "-D", "reflaxe_ruby_rails"],
      ...["-D", "railshx_strict_required_filters", "-D", "reflaxe_ruby_strict_types", "-cp", todoapp],
      ...compilerArgs,
      ...todoappSourcesArgs(todoapp),
    ],
    // The first requests come before a full compile: an editor that has just
    // started, or one whose first compile failed.
    cold: ["complete a field", "complete the columns", "find the usages of a column"],
  },
  "todoapp client": { src: join(root, "examples", "todoapp_rails", "src"), cwd: root, args: () => ["examples/todoapp_rails/build-client.hxml"] },
  "starter server": {
    src: join(starter, "src_haxe"),
    cwd: starter,
    args: () => starterServerArgs(starter),
  },
  "starter client": { src: join(starter, "src_haxe"), cwd: starter, env: { HXRUBY_GEM_ROOT: root }, args: () => ["build-client.hxml"] },
};

// One request. `at` has the cursor at `|`. `write` puts new text, with its
// cursor, before an existing text, as an unsaved edit does.
const request = (method, label, file, at, expect, more = {}) => ({ method, label, file, at, expect, ...more });
const complete = (label, file, at, names, more) => request("completion", label, file, at, names, more);
const write = (label, file, before, text, names, method = "completion", without = []) => request(method, label, file, text, names, { before, without });

const controller = "controllers/TodosController.hx";
const save = "\t\tif (!todo.save()) {";
const requests = "test_haxe/controllers/TodosHaxeRequestTest.hx";
const newRequest = "\t\t\tvar tooLong =";
const mailer = "mailers/UserMailer.hx";
const newMail = "\t\treturn mailViews(";
const newCallback = "\t\tdefaults({";
const columns = ["id", "title", "notes", "isCompleted", "priority", "userId"];
const cases = {
  "todoapp server": [
    complete("complete a field", controller, "todo.|save()", ["title", "isCompleted", "priorityLabel", "save"]),
    complete("complete the columns", controller, "Todo.f.|title", columns),
    complete("complete local and global names", controller, "\t\tvar todo = |user", ["user", "renderBoard", "Todo"]),
    complete("complete the names of criteria", controller, "where({|isCompleted", ["title", "isCompleted", "user"]),
    complete("complete the names of attributes", controller, "update({|isCompleted", ["title", "isCompleted"]),
    request("hover", "show the type of a variable", controller, "var to|do = user", "Todo"),
    request("definition", "open a column", controller, "Todo.f.ti|tle", ["models/Todo.hx: public var title"]),
    request("definition", "open a column from criteria", controller, "where({isComp|leted", ["models/Todo.hx: public var isCompleted"]),
    request("definition", "open a view", controller, "Template.of(TodoList|View)", ["views/TodoListView.hx: class TodoListView"]),
    request("definition", "open a DOM hook", controller, "TodoHooks.todoList|Id", ["shared/TodoHooks.hx: todoListId"]),
    request("signatureHelp", "show the arguments of a method", controller, "Todo.openFor(|user.id)", ["userId"]),
    request("signatureHelp", "show the arguments of a library method", controller, "params().route(|\"id\")", ["name"]),
    request("references", "find the usages of a column", "models/Todo.hx", "public var ti|tle", [
      "models/Todo.hx",
      controller,
      "views/TodoListView.hx",
      "views/TodoFormView.hx",
      "test_haxe/models/TodoHaxeTest.hx",
    ]),
    complete("complete the values of an enum", "models/User.hx", "role == |Admin", ["Admin", "Guest"]),
    complete("complete the columns in the model", "models/Todo.hx", "Todo.f.|priority.desc", columns),
    complete("complete the generated hooks", "shared/ChatRoomContract.hx", "ChatRoomHooks.|panelId", ["streamName", "targetId", "readySelector", "panelId"]),
    complete("complete the actions of a route", "routes/AppRoutes.hx", "get(\"completed\", to(TodosController, |completed)", ["index", "completed"]),
    request("definition", "open the action of a route", "routes/AppRoutes.hx", "get(\"completed\", to(TodosController, compl|eted)", [`${controller}: function completed`]),
    complete("complete the columns in a job", "jobs/SendWelcomeEmailJob.hx", "UserMailer.|withParams", ["withParams"]),
    complete("complete a field in a mailer", mailer, "to: user.|email", ["email", "name"]),
    // The texts of the locale files.
    complete("complete the texts of a level", "views/TodoIndexView.hx", "Texts.board.|addTask()", ["addTask", "openWork", "openTasks"]),
    request("definition", "open a text", "views/TodoIndexView.hx", "Texts.board.open|Work()", ["i18n/Texts.hx: board.open_work"]),
    request("signatureHelp", "show the values of a text", "views/TodoIndexView.hx", "Texts.board.openTasks(|{count", ["values"]),
    write("complete the levels of a new text", "views/TodoIndexView.hx", "\t\t\t<main ", "<p>${i18n.Texts.|}</p>", ["board"]),
    write("complete the values of a new text", "views/TodoIndexView.hx", "\t\t\t<main ", "<p>${i18n.Texts.board.openTasks({|})}</p>", ["count"]),
    // Unfinished code. Each one is a new line, so the file has a syntax error or
    // a call without its last arguments.
    write("complete after a new dot", controller, save, "todo.|\n", ["title", "save"]),
    write("complete the columns after a new dot", controller, save, "Todo.f.|\n", columns),
    write("show the arguments of a new call", controller, save, "params().route(|\n", ["name"], "signatureHelp"),
    write("complete the view of a new render", controller, save, "renderView(|\n", ["TodoIndexView", "todo"]),
    write("complete the locals of a new render", controller, save, "renderView(TodoIndexView, {|});", ["todos", "currentUser", "formTodo"]),
    write("complete the value of a local", controller, save, "renderView(TodoIndexView, {currentUser: user.|});", ["name", "canManageUsers"]),
    write("complete the model of permit", controller, save, "permit(|);", ["Todo", "todo"]),
    write("complete the attributes of permit", controller, save, "permit(Todo, [|]);", columns),
    write("complete an attribute of permit", controller, save, "permit(Todo, [title, no|]);", columns),
    write("complete the record of asJson", controller, save, "asJson(|);", ["todo", "user"]),
    write("complete a field of the record of asJson", controller, save, "asJson(todo.|, TodoJson);", ["user", "title"]),
    write("complete the type of asJson", controller, save, "asJson(todo, |);", ["TodoJson"]),
    write("complete a field of the result of asJson", controller, save, "asJson(todo, TodoJson).|\n", ["title", "priorityLabel"]),
    write("complete a JSON page", controller, save, "jsonPage(Todo.all(), TodoJson, {page: null, perPage: 2}).|\n", ["page", "items", "perPage", "hasNext"]),
    write("complete an item on a JSON page", controller, save, "jsonPage(Todo.all(), TodoJson, {page: null, perPage: 2}).items[0].|\n", ["title", "priorityLabel"]),
    write("complete a JSON value", controller, save, "render({json: todo.|});", ["user", "title"]),
    write("complete the type of jsonBody", controller, save, "jsonBody(|);", ["TodoJson"]),
    write("complete a field of the result of jsonBody", controller, save, "jsonBody(TodoJson).|\n", ["title", "priorityLabel"]),
    write("complete the actions of a filter", controller, "\t\tbeforeAction(", "beforeAction(UserAuth.authenticate, {only: [|]});", ["index", "create"]),
    write("complete the controller of a route", "routes/AppRoutes.hx", "\t\troot(", "root(to(|));", ["TodosController"]),
    write("complete the model of resources", "routes/AppRoutes.hx", "\t\troot(", "resources(|);", ["Todo"]),
    write("complete the action of a route", "routes/AppRoutes.hx", "\t\troot(", "root(to(TodosController, |));", ["index", "completed"]),
    write("complete the column of a model error", "models/Todo.hx", "\t\tvar problem =", "errors(this).add(Todo.f.|);", columns),
    write("complete the columns of a projection", "models/User.hx", "\t\tvar rows =", "Projection.group(User, [User.f.|]);", ["name", "email"]),
    write("complete the type of a new field", "models/User.hx", "\tpublic function roleLabel", "var level:|;", ["Priority", "String"]),
    // The parameters and fixtures of a test.
    complete("complete the attributes of params", requests, "params(Todo, {|title: tooLong", ["title", "isCompleted"]),
    write("complete the model of params", requests, newRequest, "post(Routes.todosPath(), {params: params(|)});", ["Todo", "user"]),
    write("complete the attributes of new params", requests, newRequest, "post(Routes.todosPath(), {params: params(Todo, {|})});", ["title", "isCompleted"]),
    write("complete the nested attributes of new params", requests, newRequest, "post(Routes.todosPath(), {params: params(User, {name: tooLong, |})});", ["email", "todosAttributes"]),
    write("complete the next attribute of new params", requests, newRequest, "post(Routes.todosPath(), {params: params(Todo, {title: tooLong, |})});", ["isCompleted"]),
    write("complete the value of a param", requests, newRequest, "post(Routes.todosPath(), {params: params(Todo, {title: user.|})});", ["name", "email"]),
    write("complete the attributes of an association", requests, newRequest, "post(Routes.todosPath(), {params: params(User, {todosAttributes: [{|}]})});", ["title", "isCompleted", "_destroy", "userAttributes"]),
    write("complete the next attribute of an association", requests, newRequest, "post(Routes.todosPath(), {params: params(User, {todosAttributes: [{title: tooLong, |}]})});", ["isCompleted"]),
    write("complete the value of an attribute of an association", requests, newRequest, "post(Routes.todosPath(), {params: params(User, {todosAttributes: [{title: user.|}]})});", ["name", "email"]),
    write("complete a member of a collection", requests, newRequest, "includes([user], |);", ["user"]),
    write("complete a field of a member", requests, newRequest, "includes([\"Ada\"], user.|);", ["name", "email"]),
    write("complete the messages of the flash", requests, newRequest, "flash.|\n", ["notice", "alert"]),
    write("complete the time to travel to", requests, newRequest, "rails.test.TimeTravel.travelTo(rails.active_support.Durations.days(2).|);", ["fromNow", "ago"]),
    write("complete the model of a fixture", requests, newRequest, "rails.test.Fixtures.fixture(|);", ["Todo", "user"]),
    write("complete the factory model", requests, newRequest, "rails.test.Factories.createList(|);", ["Todo", "user"]),
    write("complete factory attributes", requests, newRequest, "rails.test.Factories.build(Todo, {|});", ["title", "isCompleted"]),
    write("complete a factory result", requests, newRequest, "rails.test.Factories.createList(Todo, 2, {})[0].|\n", ["title", "save"]),
    write("complete a field of a fixture", requests, newRequest, "rails.test.Fixtures.fixture(Todo, \"ship\").|\n", ["title", "save"]),
    // The views and callbacks of a mailer.
    write("complete the headers of a new mail", mailer, newMail, "return mailViews({|}, {html: WelcomeEmailHtmlView});", ["to", "subject"]),
    write("complete the value of a mail header", mailer, newMail, "return mailViews({to: user.|}, {html: WelcomeEmailHtmlView});", ["email", "name"]),
    write("complete the parts of a new mail", mailer, newMail, "return mailViews({to: user.email}, {|});", ["html", "text"]),
    write("complete the view of a mail part", mailer, newMail, "return mailViews({to: user.email}, {html: |});", ["WelcomeEmailHtmlView"]),
    write("complete the locals of a new mail", mailer, newMail, "return mailViews({to: user.email}, {html: WelcomeEmailHtmlView, text: WelcomeEmailTextView}, {|});", ["name", "roleLabel"]),
    write("complete the value of a mail local", mailer, newMail, "return mailViews({to: user.email}, {html: WelcomeEmailHtmlView, text: WelcomeEmailTextView}, {name: user.|});", ["name", "email"]),
    write("complete the method of a mail callback", mailer, newCallback, "beforeAction(|);", ["welcome"]),
    write("complete the method of a delivery callback", mailer, newCallback, "beforeDeliver(|);", ["welcome"]),
    write("complete the actions of a mail callback", mailer, newCallback, "afterAction(welcome, {only: [|]});", ["welcome"]),
    write("complete the options of a mail callback", mailer, newCallback, "afterAction(welcome, {|});", ["only", "except"]),
    write("complete the method of a rescue", mailer, newCallback, "rescueFrom(rails.active_record.RecordNotFound, |);", ["welcome"]),
    write("complete the default headers of a mailer", mailer, newCallback, "defaults({|});", ["from", "replyTo"]),
    write("complete a name in markup", "views/TodoIndexView.hx", "\t\t\t<main ", "<p>${|}</p>", ["todos", "currentUser"]),
    write("complete a name in unclosed markup code", "views/TodoIndexView.hx", "\t\t\t<main ", "<p>${|</p>", ["todos", "currentUser"]),
    write("complete a field in unclosed markup code", "views/TodoIndexView.hx", "\t\t\t<main ", "<p>${currentUser.|</p>", ["name", "canManageUsers"]),
    write("complete a field in unclosed code at the end of markup", "views/TodoIndexView.hx", "\t\t\t</main></>;", "<p>${currentUser.|</p>", ["name", "canManageUsers"]),
    write("complete a field in an unclosed attribute", "views/TodoIndexView.hx", "\t\t\t</main></>;", "<p title=${currentUser.|></p>", ["name", "canManageUsers"]),
    write("complete a field in markup", "views/TodoIndexView.hx", "\t\t\t<main ", "<p title=${currentUser.|}></p>", ["name", "canManageUsers"]),
    // The attributes of a tag. A name that is on the tag already is not offered again.
    write("complete an attribute", "views/TodoIndexView.hx", "\t\t\t<main ", "<p |></p>", ["id", "class", "aria-label"]),
    write("complete an attribute between two others", "views/TodoIndexView.hx", "\t\t\t<main ", "<input type=\"text\" | name=\"q\" />", ["placeholder", "class"], "completion", ["type", "name"]),
    write("complete an attribute with its first letters", "views/TodoIndexView.hx", "\t\t\t<main ", "<a hr|></a>", ["href", "target"]),
    write("complete an attribute of an unclosed tag", "views/TodoIndexView.hx", "\t\t\t<main ", "<img |", ["src", "alt"]),
    write("complete an attribute of a Rails tag", "views/TodoIndexView.hx", "\t\t\t<main ", "<link_to url=${routes.Routes.todosPath()} |>All</link_to>", ["text", "class", "data-turbo-method"], "completion", ["url", "href"]),
    write("complete an attribute of a tag with a fixed list", "views/TodoIndexView.hx", "\t\t\t<main ", "<truncate |/>", ["text", "length", "omission"], "completion", ["class"]),
    write("complete an attribute of a partial", "views/TodoIndexView.hx", "\t\t\t<main ", "<partial |/>", ["template", "locals"], "completion", ["class"]),
    write("complete an attribute of a component", "views/TodoIndexView.hx", "\t\t\t<main ", "<component |></component>", ["component", "template", "locals", "slot"], "completion", ["class"]),
    write("complete the locals of a partial", "views/TodoIndexView.hx", "\t\t\t<main ", "<partial template=${TodoListView} locals=${{|}} />", ["todos"]),
    write("complete an attribute of a form field", "views/TodoFormView.hx", "\t\t\t<submit ", "<text_field |/>", ["name", "placeholder"], "completion", ["type"]),
    write("complete an attribute of a select over rows", "views/TodoFormView.hx", "\t\t\t<submit ", "<select name=${Todo.f.userId} options=${[todo.user]} |/>", ["value", "label", "group", "required"], "completion", ["options"]),
    write("complete the rows of a new select", "views/TodoFormView.hx", "\t\t\t<submit ", "<select name=${Todo.f.userId} options=${todo.|} />", ["title", "user"]),
    write("complete the value of a select over rows", "views/TodoFormView.hx", "\t\t\t<submit ", "<select name=${Todo.f.userId} options=${[todo.user]} value=${models.User.f.|} />", ["id", "name"]),
    write("complete the label of a select over rows", "views/TodoFormView.hx", "\t\t\t<submit ", "<select name=${Todo.f.userId} options=${[todo]} value=${Todo.f.id} label=${row -> row.|} />", ["title", "priority"]),
    request("diagnostics", "a correct controller has no error", controller, null, []),
    request("diagnostics", "a correct model has no error", "models/Todo.hx", null, []),
  ],
  "todoapp client": [
    complete("complete the shared hooks", "client/TodoClient.hx", "TodoHooks.|formClass", ["formClass", "todoListId"]),
    complete("complete a DOM element", "client/TodoClient.hx", "form.|addEventListener", ["addEventListener", "classList"]),
    request("hover", "show the type of a parameter", "client/TodoClient.hx", "captureTodoSubmit(fo|rm:", "Null"),
    request("definition", "open shared code", "client/TodoClient.hx", "TodoRules.title|Problem", ["shared/TodoRules.hx: titleProblem"]),
    write("show the arguments of a new call", "client/TodoClient.hx", "\t\tif (form == null) {", "flash(|);", ["message"], "signatureHelp"),
    write("complete after a new dot", "client/TodoClient.hx", "\t\tif (form == null) {", "Turbo.|\n", ["onLoad", "onSubmitEnd"]),
    request("diagnostics", "the browser code has no error", "client/TodoClient.hx", null, []),
  ],
  "starter server": [
    write("complete the locals of a new render", "controllers/HomeController.hx", "\t\trenderView(", "renderView(HomeIndexView, {|});", ["appName"]),
    complete("complete the methods of a controller", "controllers/HomeController.hx", "\t\t|renderView(", ["renderView", "redirectTo", "HomeIndexView"]),
    request("definition", "open a view", "controllers/HomeController.hx", "renderView(HomeIndex|View", ["views/HomeIndexView.hx: class HomeIndexView"]),
    write("complete the options of a new render", "controllers/HomeController.hx", "\t\trenderView(", "renderView(HomeIndexView, {appName: \"\"}, {|});", ["layout", "status"]),
    request("hover", "show the type of a local in markup", "views/HomeIndexView.hx", "${app|Name}", "String"),
    write("complete a name in markup", "views/HomeIndexView.hx", "\t\t\t\t<h1>", "<p>${|}</p>", ["appName"]),
    request("diagnostics", "the controller has no error", "controllers/HomeController.hx", null, []),
  ],
  "starter client": [
    complete("complete the methods of a class", "client/Boot.hx", "Async.|delay", ["delay"]),
    complete("complete a DOM element", "client/Boot.hx", "documentElement.|setAttribute", ["setAttribute", "classList"]),
    request("hover", "show the type of a function", "client/Boot.hx", "ready|Soon();", "TFun"),
    request("diagnostics", "the browser code has no error", "client/Boot.hx", null, []),
  ],
};

// Faults in saved files that the todoapp requests below do not edit. An editor
// must still answer in the other files, and must show the fault in its own file.
const faults = [
  { file: "models/User.hx", from: "@:railsEnum({validate: true})", to: "@:railsEnum({validated: true})", message: "unknown option validated" },
  { file: "shared/ChatRoomHooks.hx", from: "TodoHooks.chatListId;", to: '"not a dom id";', message: "selector-safe DOM id" },
  { file: "views/TodoListView.hx", from: "todo.title", to: "todo.titel", message: "titel" },
];
const answeredBesideFaults = [
  "complete a field",
  "complete the names of criteria",
  "open a column",
  "complete the locals of a new render",
  "complete a field in markup",
  "complete the generated hooks",
];

let failures = 0;
const times = [];

for (const signal of ["SIGINT", "SIGTERM"]) {
  process.on(signal, () => {
    cleanUp();
    process.exit(1);
  });
}

main().then(
  () => {
    cleanUp();
    if (failures > 0) {
      console.error(`[editor-requests] FAILED: ${failures} request(s) failed.`);
      process.exit(1);
    }
    times.sort((a, b) => a - b);
    console.log(`[editor-requests] OK: ${times.length} requests, median ${times[times.length >> 1]} ms, longest ${times.at(-1)} ms`);
  },
  (error) => {
    cleanUp();
    console.error(error instanceof Error ? error.stack : error);
    process.exit(1);
  },
);

function cleanUp() {
  stopServers();
  rmSync(work, { force: true, recursive: true });
}

async function main() {
  mkdirSync(work, { recursive: true });
  cpSync(join(root, "examples", "todoapp_rails", "src"), todoapp, { recursive: true });
  // Rails owns this file. The compiler looks for it above the sources.
  mkdirSync(join(work, "test", "fixtures"), { recursive: true });
  writeFileSync(join(work, "test", "fixtures", "todos.yml"), "ship:\n  title: Ship\n");
  createStarterApp(starter);

  const only = process.argv[2];
  const names = Object.keys(builds).filter((name) => only == null || name === only);
  if (names.length === 0) throw new Error(`Unknown build ${only}. The builds are: ${Object.keys(builds).join(", ")}.`);
  // One server for each build, as in an editor. The builds run together.
  await Promise.all(names.map(runBuild));
}

async function runBuild(name) {
  const build = builds[name];
  const { port } = await startOwnServer({ cwd: build.cwd, env: { ...process.env, ...build.env } });
  const server = { name, build, port };
  for (const label of build.cold ?? []) await check(server, "before the first compile", find(name, label));

  // An editor starts with this compile, which fills the cache of the server.
  const output = await send(server, ["--no-output", "-D", "message.no-color"]);
  if (output.includes("\x02")) throw new Error(`${name}: the first compile failed.\n${output}`);
  if (name === "todoapp server") {
    // A saved edit removes the file from the cache. Haxe then types each class
    // that needs it again, and runs the macros of that class in the request.
    for (const file of ["models/Role.hx", "models/Todo.hx", "shared/TodoHooks.hx"]) await invalidate(server, file);
  }
  const chosen = process.argv[3];
  for (const item of cases[name]) {
    if (chosen == null || item.label.includes(chosen)) await check(server, "", item);
  }
  if (name !== "todoapp server" || chosen != null) return;

  for (const { file, from, to } of faults) {
    const path = join(build.src, file);
    writeFileSync(path, replaceOnce(readFileSync(path, "utf8"), from, to));
    await invalidate(server, file);
  }
  for (const label of answeredBesideFaults) await check(server, "with faults in other files", find(name, label));
  for (const { file, message } of faults) {
    await check(server, "", request("diagnostics", "show the fault of a file", file, null, [message]));
  }
}

function find(name, label) {
  const item = cases[name].find((candidate) => candidate.label === label);
  if (item == null) throw new Error(`${name} has no request "${label}".`);
  return item;
}

async function check(server, state, item) {
  let problem = await answerProblem(server, item, 0);
  // Haxe 4.3 mixes up two files in a request: when a macro file has an expression
  // at the character offset of the cursor, completion in the other file loses the
  // expected type. Then each edit of a macro can fail a correct request. An error
  // of RailsHx does not depend on the offset, so it is still there after a move.
  if (problem != null && item.at != null && (await answerProblem(server, item, 60)) == null) {
    console.log(`[editor-requests] ${server.name}: "${item.label}" has no answer only at one offset (a fault of Haxe).`);
    problem = null;
  }
  if (problem != null) {
    failures += 1;
    console.error(`[editor-requests] ${server.name}${state && `, ${state}`}: ${item.label} (${item.file}): ${problem}`.slice(0, 1500));
  }
}

// Sends the request with `blankLines` more lines at the top of the file. Gives what is wrong with the answer, or null.
async function answerProblem(server, item, blankLines) {
  const file = join(server.build.src, item.file);
  const saved = readFileSync(file, "utf8");
  const written = item.before == null ? saved : replaceOnce(saved, item.before, `${item.at.replace("|", "")}\n${item.before}`);
  const text = "\n".repeat(blankLines) + written;
  const unsaved = text !== saved;
  const [head, tail] = item.at?.split("|") ?? ["", ""];
  const index = text.indexOf(head + tail);
  if (index < 0) throw new Error(`${item.file} does not contain ${head + tail}; the request "${item.label}" is wrong.`);
  const params = {
    file,
    // Haxe counts characters, and JavaScript counts UTF-16 units.
    ...(item.at == null ? {} : { offset: [...text.slice(0, index + head.length)].length, wasAutoTriggered: true }),
    ...(unsaved ? { contents: text } : {}),
    ...(item.method === "references" ? { kind: "withBaseAndDescendants" } : {}),
  };
  // An editor does this when the user types. Haxe reads the saved file otherwise.
  if (unsaved) await invalidate(server, item.file);
  const started = Date.now();
  const output = await send(server, ["-D", "display-details", "--no-output"], { method: `display/${item.method}`, params });
  times.push(Date.now() - started);
  return problemOf(item, output, server.build.src);
}

// What is wrong with the answer, or null.
function problemOf(item, output, src) {
  const line = output.split("\n").find((candidate) => candidate.startsWith("{"));
  // Haxe answers a diagnostics request without a finding with no text at all.
  if (line == null && !(item.method === "diagnostics" && output.trim() === "")) return `no answer:\n${output}`;
  const answer = line == null ? { result: { result: [] } } : JSON.parse(line);
  if (answer.error != null) return `an error instead of an answer: ${JSON.stringify(answer.error.data ?? answer.error)}`;
  const { result } = answer.result;
  if (result == null) return "an empty answer";
  if (item.method === "diagnostics") {
    const found = result.flatMap(({ diagnostics }) => diagnostics).filter(({ severity }) => severity === 1).map(({ args }) => JSON.stringify(args));
    if (item.expect.length === 0) return found.length === 0 ? null : `unexpected errors: ${found.join("; ")}`;
    return missing(item.expect, found, (message, text) => text.includes(message));
  }
  if (item.method === "hover") {
    const shown = JSON.stringify(result.item?.type ?? null);
    return new RegExp(`^\\{"kind":"${item.expect}"|"typeName":"${item.expect}"`).test(shown) ? null : `expected the type ${item.expect}: ${shown}`;
  }
  if (item.method === "signatureHelp") {
    return missing(item.expect, result.signatures.flatMap(({ args }) => args.map(({ name }) => name)));
  }
  if (item.method === "definition" || item.method === "references") {
    // Haxe has no place for a type that a macro wrote. An editor skips that null.
    const places = result.filter((place) => place != null).map(({ file, range }) => ({
      file: file.slice(src.length + 1),
      line: file.startsWith(src) ? readFileSync(file, "utf8").split("\n")[range.start.line] : "",
    }));
    return missing(item.expect, places, (wanted, { file, line: text }) => {
      const [wantedFile, wantedText = ""] = wanted.split(": ");
      return file === wantedFile && text.includes(wantedText);
    });
  }
  const names = result.items.map(({ args }) => args?.field?.name ?? args?.name ?? args?.path?.typeName);
  const unwanted = (item.without ?? []).filter((name) => names.includes(name));
  return missing(item.expect, names) ?? (unwanted.length === 0 ? null : `${unwanted.join(", ")} must not be offered`);
}

function missing(expected, found, matches = (wanted, name) => wanted === name) {
  const absent = expected.filter((wanted) => !found.some((candidate) => matches(wanted, candidate)));
  if (absent.length === 0) return null;
  return `no ${absent.join(", ")} in ${found.length} result(s): ${JSON.stringify(found.slice(0, 12))}`;
}

function replaceOnce(text, from, to) {
  if (!text.includes(from)) throw new Error(`the source does not contain ${JSON.stringify(from)}; the edit is wrong.`);
  return text.replace(from, () => to);
}

function invalidate(server, file) {
  return sendRaw(server, ["--display", JSON.stringify({ jsonrpc: "2.0", id: 1, method: "server/invalidate", params: { file: join(server.build.src, file) } })]);
}

function send(server, args, call = null) {
  return sendRaw(server, [
    ...["--cwd", server.build.cwd, ...args, ...server.build.args()],
    ...(call == null ? [] : ["--display", JSON.stringify({ jsonrpc: "2.0", id: 1, ...call })]),
  ]);
}

// The protocol of `haxe --wait`: the arguments in lines, then a zero byte. A
// `haxe --connect` for each request would start one process more.
function sendRaw(server, args) {
  return new Promise((resolvePromise, reject) => {
    const socket = net.connect(server.port, "127.0.0.1");
    let output = "";
    socket.setEncoding("utf8");
    socket.setTimeout(120000, () => socket.destroy(new Error(`${server.name}: the compile server did not answer in 120 s.`)));
    socket.on("connect", () => socket.write(`${args.join("\n")}\n\0`));
    socket.on("data", (data) => {
      output += data;
    });
    socket.on("end", () => resolvePromise(output));
    socket.on("error", reject);
  });
}
