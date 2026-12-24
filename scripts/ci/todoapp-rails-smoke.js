#!/usr/bin/env node

// Checks of examples/todoapp_rails that its snapshot cannot hold.
//
// The generated Ruby, ERB, migrations, routes, and Haxe-authored tests of the app
// are the snapshot test/snapshots/m1/todoapp_rails. The code that must not compile
// is in test/fixtures/negative (npm run test:negative). What is left:
//
//   1. the export of the typed hooks for Playwright;
//   2. the Haxe browser client, which Genes writes as JavaScript with source maps;
//   3. the hint that `rake hxruby:compile` adds to a compiler error;
//   4. source files that people copy from: Haxe stays the owner of routes, views,
//      and hooks.
//
// This lane does not compile the app to Ruby.

const { existsSync, mkdirSync, readFileSync, rmSync, writeFileSync } = require("node:fs");
const { join, resolve } = require("node:path");
const { spawnSyncBounded, vendoredReflaxeSrc } = require("./lib/haxe-compile");
const { sourceMapProblems } = require("./lib/source-map-evidence");

const root = resolve(__dirname, "..", "..");
const exampleDir = join(root, "examples", "todoapp_rails");
const sourceDir = join(exampleDir, "src");
const clientOutputDir = join(exampleDir, "tmp", "client");

function fail(message, result = null) {
  if (result != null) {
    process.stdout.write(result.stdout ?? "");
    process.stderr.write(result.stderr ?? "");
  }
  console.error(`[todoapp-rails] ${message}`);
  process.exit(1);
}

function haxe(args) {
  const result = spawnSyncBounded("haxe", args, { cwd: root, encoding: "utf8", stdio: ["ignore", "pipe", "pipe"] });
  if (result.status !== 0) fail(`haxe ${args.join(" ")} failed.`, result);
}

/** The file has each text of `has`, and none of `hasNot`. */
function checkText({ file, has = [], hasNot = [] }) {
  const text = readFileSync(join(exampleDir, file), "utf8");
  const problems = [
    ...has.filter((expected) => !text.includes(expected)).map((expected) => `is missing: ${expected}`),
    ...hasNot.filter((forbidden) => text.includes(forbidden)).map((forbidden) => `must not have: ${forbidden}`),
  ];
  if (problems.length > 0) fail(problems.map((problem) => `${file} ${problem}`).join("\n"));
}

function exportTodoHooks() {
  haxe(["-lib", "railshx.client", "-cp", sourceDir, "-main", "tools.ExportTodoHooks", "--interp"]);
}

function checkClientBuild() {
  checkText({
    file: "build-client.hxml",
    has: [
      "-lib railshx.client",
      "--macro genes.Generator.use()",
      "--macro reflaxe.js.Async.enable()",
    ],
    // The client uses `-lib railshx.client`, not the library of the Ruby target.
    hasNot: ["-lib reflaxe.ruby"],
  });
  haxe([join(exampleDir, "build-client.hxml")]);
  for (const file of [
    "_todo_client_tmp.js",
    "client/TodoClient.js",
    "reflaxe/js/Async.js",
    "rails/turbo/Turbo.js",
    "genes/Register.js",
  ]) {
    if (!existsSync(join(clientOutputDir, file))) fail(`the client build did not write ${file}.`);
  }
  // The entry, the app module, and one RailsHx std module must each point at a
  // map beside it that carries the Haxe text. Checking the files, not the
  // define, is the point: the old `-D source-map` define compiled fine and
  // wrote no map. The materializer checks every copied module.
  const sourceMapFailures = [
    ...sourceMapProblems(join(clientOutputDir, "_todo_client_tmp.js"), { haxeSource: "src/client/TodoClient.hx", embedsSources: true }),
    ...sourceMapProblems(join(clientOutputDir, "client", "TodoClient.js"), { haxeSource: "src/client/TodoClient.hx", embedsSources: true }),
    ...sourceMapProblems(join(clientOutputDir, "rails", "turbo", "Turbo.js"), { haxeSource: "std/rails/turbo/Turbo.hx", embedsSources: true }),
  ];
  if (sourceMapFailures.length > 0) fail(`the client build did not write usable source maps:\n  ${sourceMapFailures.join("\n  ")}`);
  checkText({
    file: "tmp/client/client/TodoClient.js",
    has: [
      "static async hideAfterDelay",
      "await Async.delay(milliseconds)",
      "static async removeClassAfterDelay",
      "Turbo.addFetchRequestHeader",
    ],
    // Turbo Streams change the page. The client must not do it with the DOM.
    hasNot: [
      'document.createElement("li")',
      ".innerHTML =",
      "insertBefore(item",
      "static async syncChatPanel",
      "await Async.delay(0)",
      ".client.subscribe(consumer",
      'Consumer.subscribe(consumer, "Channels::ChatMessagesChannel"',
      'Turbo.renderStreamMessage(Turbo.stream("prepend", "railshx-chat-list"',
      "static escapeHtml(value)",
      // The marker that Genes uses for async functions.
      "__async_marker__",
    ],
  });
}

// The Rake tasks add Rails-level hints to plain Haxe type errors
// (lib/hxruby/diagnostic_hints.rb). The unit test owns the matcher. This runs the
// real `hxruby:compile` task on a negative case, so it proves that the text of the
// real compiler still has a shape that the matcher knows. The compiler error must
// stay as written, and the hint must follow it.
function checkRakeCompileHint() {
  const appDir = join(exampleDir, "tmp", "smoke", "rake_hint_app");
  rmSync(appDir, { force: true, recursive: true });
  mkdirSync(appDir, { recursive: true });
  writeFileSync(join(appDir, "Rakefile"), 'require "hxruby/tasks"\n');
  writeFileSync(join(appDir, "build.hxml"), [
    `-D ruby_output=${join(appDir, "out")}`,
    "-D reflaxe_runtime",
    "-D reflaxe_ruby_rails",
    `-cp ${join(root, "src")}`,
    `-cp ${sourceDir}`,
    `-cp ${join(root, "test", "fixtures", "negative", "rails_views", "unknown_route_helper")}`,
    `-cp ${vendoredReflaxeSrc}`,
    "--macro reflaxe.ruby.CompilerBootstrap.Start()",
    "--macro reflaxe.ruby.CompilerInit.Start()",
    "-main Main",
    "",
  ].join("\n"));
  const result = spawnSyncBounded("ruby", ["-I", join(root, "lib"), "-S", "rake", "hxruby:compile"], {
    cwd: appDir,
    encoding: "utf8",
    stdio: ["ignore", "pipe", "pipe"],
  });
  const lines = (result.stderr ?? "").split("\n");
  const errorLine = lines.findIndex((line) => line.includes("Class<routes.Routes> has no field missingPath"));
  const hintLine = lines.findIndex((line) => line.startsWith("[hxruby] hint: ") && line.includes("`missingPath` is not a route helper.")
    && line.includes("bundle exec rake hxruby:gen:routes"));
  if (result.status === 0 || errorLine < 0 || hintLine <= errorLine) {
    fail("hxruby:compile did not print the compiler error and then the RailsHx route hint.", result);
  }
}

const sources = [
  {
    file: "README.md",
    has: [
      "RailsHx Todo App",
      "Compile-time model metadata",
      "ParamsMacro.requirePermit",
      "ViewMacro.renderTemplate",
      "Haxe-authored Rails migration",
      "<text_area>",
      "Haxe-authored JavaScript",
      "models/ChatMessage.hx",
      "shared/ChatRoomContract.hx",
      "views/ChatPanelView.hx",
      "views/ChatMessageView.hx",
    ],
  },
  // Typed route declarations, not raw route output. The snapshot todoapp_rails has the routes.rb.
  {
    file: "src/routes/AppRoutes.hx",
    has: [
      "@:railsRoutes",
      "static final routes = {",
      "DeviseRoutes.deviseFor(UserAuth.scope, {only: [Sessions]});",
      "root(to(TodosController, index));",
      "resources(Todo, TodosController, {only: [index, create]}, {",
      "resources(ChatMessage, ChatMessagesController, {only: [index, create]});",
      "resources(User, UsersController, {only: [index, create, update, destroy]});",
      "collection({",
      'get("completed", to(TodosController, completed));',
      "member({",
      'patch("complete", to(TodosController, complete));',
      'post("guest", to(SessionsController, createGuest), {asName: routeName("guest_sign_in")});',
      'get("reports(/:year)", to(TodosController, optionalReport), {asName: routeName("optional_report")});',
      'get("files/*path", to(TodosController, file), {asName: routeName("file")});',
    ],
    hasNot: [
      '"todos#index"',
      'writeFile("config/routes.rb"',
    ],
  },
  // The generated extern also has the route that Rails owns.
  {
    file: "src/routes/Routes.hx",
    has: [
      '@:native("users_path")',
      '@:native("chat_messages_path")',
      "public static function chatMessagesPath():String;",
      "public static function usersPath():String;",
      '@:native("user_path")',
      "public static function userPath(id:RouteParam):String;",
      '@:native("completed_todos_path")',
      "public static function completedTodosPath():String;",
      '@:native("complete_todo_path")',
      "public static function completeTodoPath(id:RouteParam):String;",
      '@:native("optional_report_path")',
      "public static function optionalReportPath():String;",
      '@:native("file_path")',
      "public static function filePath(path:RouteParam):String;",
      '@:native("new_user_session_path")',
      "public static function newUserSessionPath():String;",
      '@:native("destroy_user_session_path")',
      "public static function destroyUserSessionPath():String;",
      '@:native("guest_sign_in_path")',
      "public static function guestSignInPath():String;",
      '@:native("legacy_health_path")',
      "public static function legacyHealthPath():String;",
    ],
  },
  {
    file: "src/rails/config/routes_rails_owned.rb",
    has: [
      "Rails-owned route fixture.",
      'get "/rails-owned-health"',
      'as: :legacy_health',
      'mount ActionCable.server => "/cable"',
    ],
  },
  {
    file: "src/rails/test/controllers/routes_test.rb",
    has: [
      "class RoutesTest < ActionDispatch::IntegrationTest",
      "assert_routing({ path: \"/\", method: :get }, { controller: \"todos\", action: \"index\" })",
      "assert_recognizes({ controller: \"todos\", action: \"create\" }, { path: \"/todos\", method: :post })",
      "assert_recognizes({ controller: \"chat_messages\", action: \"create\" }, { path: \"/chat_messages\", method: :post })",
      "assert_recognizes({ controller: \"todos\", action: \"completed\" }, { path: \"/todos/completed\", method: :get })",
      "assert_recognizes({ controller: \"todos\", action: \"complete\", id: \"42\" }, { path: \"/todos/42/complete\", method: :patch })",
      "assert_recognizes({ controller: \"todos\", action: \"optional_report\", year: \"2026\" }, { path: \"/reports/2026\", method: :get })",
      "assert_recognizes({ controller: \"todos\", action: \"file\", path: \"docs/readme\" }, { path: \"/files/docs/readme\", method: :get })",
      "assert_equal \"/rails-owned-health\", legacy_health_path",
      "get legacy_health_path",
      "Routes.legacyHealthPath()",
    ],
  },
  // The views stay HHX: no ERB text.
  {
    file: "src/views/ApplicationLayoutView.hx",
    has: [
      '@:railsTemplate("layouts/application")',
      '@:railsTemplateAst("render")',
      "<doctype_html />",
      "<csrf_meta_tags />",
      '<yield_content name="head" />',
      '<stylesheet_link_tag name="application" data-turbo-track="reload" />',
      "<javascript_importmap_tags />",
      "<rails_yield />",
    ],
    hasNot: [
      "public static var body",
      "public static var erb",
      "public static var template",
      "<%",
    ],
  },
  {
    file: "src/views/TodoIndexView.hx",
    has: [
      '@:railsTemplateAst("render")',
      "return <>",
      '<content_for name=${TodoHooks.headSlot}>',
      '<meta name=${TodoHooks.templateMetaName} content=${TodoHooks.templateMetaContent} />',
      '<main class=${TodoHooks.shellClass}>',
      '<partial template=${Template.of(TodoComposerView)}',
      '<partial template=${Template.of(TodoListView)}',
      '<partial template=${Template.of(ChatPanelView)}',
      '<partial template=${Template.of(TodoDashboardView)}',
    ],
    hasNot: [
      "@:railsAllowRawErb",
      "public static var body",
      "public static var erb",
      "public static var template",
      "<%",
      "<%=",
    ],
  },
  {
    file: "src/shared/TodoHooks.hx",
    has: [
      "class TodoHooks",
      "abstract CssClass(String)",
      'public static inline var formClass:CssClass = "todo-form";',
      'public static inline var chatFormClass:CssClass = "chat-form";',
      'public static inline var chatPanelId:DomId = "railshx-chat-panel";',
      'public static inline var chatListId:DomId = "railshx-chat-list";',
      'public static inline var openWorkId:DomId = "open-work";',
      'public static inline var boundAttr:DataAttr = "data-railshx-bound";',
      'public static inline var sessionAttr:DataAttr = "data-railshx-session";',
      "public static inline function classSelector",
      "public static inline function idSelector",
    ],
  },
  {
    file: "src/shared/ChatRoomHooks.hx",
    has: [
      "class ChatRoomHooks",
      "@:hotwireHooks",
      'stream:ChatRoomStream = "todoapp:chat"',
      "target:DomId = TodoHooks.chatListId",
      'ready:Selector = "turbo-cable-stream-source[connected]"',
      "panelId:DomId = TodoHooks.chatPanelId",
    ],
  },
  {
    file: "src/shared/ChatRoomContract.hx",
    has: [
      "@:hotwireContract",
      "class ChatRoomContract",
      "static final stream = ChatRoomHooks.streamName()",
      "static final target = ChatRoomHooks.targetId()",
      "static final row:Template<ChatMessageLocals> = Template.of(ChatMessageView)",
      "panelTarget():StreamTarget",
      "return StreamTarget.named(ChatRoomHooks.panelId)",
      "messageLocals(message:ChatMessage):ChatMessageLocals",
    ],
  },
  // Haxe owns the hooks of the browser tests. `exportTodoHooks` above writes todo_hooks.ts.
  {
    file: "src/tools/ExportTodoHooks.hx",
    has: [
      "import shared.ChatRoomHooks;",
      "import shared.TodoHooks;",
      "examples/todoapp_rails/src/e2e/todo_hooks.ts",
      "TodoHooks.classSelector(TodoHooks.formClass)",
      "TodoHooks.classSelector(TodoHooks.chatFormClass)",
      "ChatRoomHooks.streamName()",
      "ChatRoomHooks.targetSelector()",
      "ChatRoomHooks.readySelector()",
    ],
  },
  {
    file: "src/e2e/todo_hooks.ts",
    has: [
      "// Generated by examples/todoapp_rails/src/tools/ExportTodoHooks.hx.",
      'form: "todo-form"',
      'chatForm: "chat-form"',
      'chatPanel: "railshx-chat-panel"',
      'scrollLinks: "[data-railshx-scroll]"',
      'sessionForms: "[data-railshx-session]"',
      'chatForms: ".chat-form"',
      'chatPanel: "#railshx-chat-panel"',
      'chatRoom: "todoapp:chat"',
      'chatStreamSourceConnected: "turbo-cable-stream-source[connected]"',
      'openWork: "#open-work"',
    ],
  },
  // The spec uses the exported hooks, not an inline selector.
  {
    file: "src/e2e/todoapp.spec.ts",
    has: [
      "import { hooks } from './todo_hooks'",
      "hooks.selectors.form",
      "hooks.selectors.sessionForms",
      "hooks.selectors.chatForms",
      "hooks.selectors.chatPanel",
      "hooks.selectors.chatStreamSourceConnected",
      "hooks.attrs.bound",
      "hooks.selectors.openWork",
      "lets admins create, update, and remove users through typed RailsHx CRUD",
      "Admin-only RailsHx user management",
      "await loginAsOwner(page)",
    ],
    hasNot: [
      "locator('turbo-cable-stream-source[connected]')",
    ],
  },
  // The status text of the native Turbo stream element.
  {
    file: "src/assets/stylesheets/application.css",
    has: [
      ".chat-panel turbo-cable-stream-source",
      ".chat-panel turbo-cable-stream-source::after",
      ".chat-panel turbo-cable-stream-source[connected]::after",
      'content: "live";',
    ],
  },
  // The materialized app gets the importmap pins and the cable adapter, and no hand-written ActionCable boot code.
  {
    file: "../../scripts/rails/todoapp.js",
    has: [
      'pin "@rails/actioncable", to: "actioncable.esm.js"',
      'pin "railshx/todo_client", to: "railshx/todo_client.js"',
      'writeFile("config/cable.yml"',
      "adapter: test",
      'import("railshx/todo_client")',
    ],
    hasNot: [
      'import * as ActionCable from "@rails/actioncable"',
      "window.ActionCable = ActionCable",
      "include ActionCable::TestHelper",
    ],
  },
];

exportTodoHooks();
checkClientBuild();
checkRakeCompileHint();
sources.forEach(checkText);
console.log("[todoapp-rails] OK");
