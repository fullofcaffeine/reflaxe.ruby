"use strict";

/**
 * Writes a larger Rails app for the compile benchmarks: the todoapp source,
 * plus copies of its board (models, controllers, views, shared names,
 * migrations, tests and browser code) under other names.
 *
 * Why: the todoapp has about 45 server types. A cost that grows with the size
 * of the app is hard to see there. The copies keep the proportions of a real
 * app: `User`, its session, the layout and the route file exist once, and each
 * copy adds its own two models, two controllers and eight views to them.
 *
 * The app is compile input only. Nothing runs it.
 *
 *   node scripts/benchmark/larger-app.js <directory> [copies]
 */

const { cpSync, existsSync, mkdirSync, readFileSync, readdirSync, statSync, writeFileSync } = require("node:fs");
const { dirname, join, resolve } = require("node:path");

const source = resolve(__dirname, "..", "..", "examples", "todoapp_rails", "src");

// Regular plurals, so that the copies follow the same Rails names as `todos`.
const nouns = ["Task", "Ticket", "Event", "Invoice", "Report", "Project", "Product", "Document", "Payment", "Booking", "Lesson", "Recipe"];

// The files of the board. Everything else exists once.
const boardFiles = [
  "models/Todo.hx",
  "models/ChatMessage.hx",
  "models/Priority.hx",
  "controllers/TodosController.hx",
  "controllers/ChatMessagesController.hx",
  "shared/TodoHooks.hx",
  "shared/TodoJson.hx",
  "shared/TodoRules.hx",
  "shared/ChatRoomContract.hx",
  "shared/ChatRoomHooks.hx",
  "views/ChatMessageView.hx",
  "views/ChatPanelView.hx",
  "views/TodoCardView.hx",
  "views/TodoDashboardView.hx",
  "views/TodoFormView.hx",
  "views/TodoIndexView.hx",
  "views/TodoListView.hx",
  "views/TodoSummaryView.hx",
  "migrations/CreateTodos.hx",
  "migrations/CreateChatMessages.hx",
  "migrations/UpdateTodos.hx",
  "migrations/DeduplicateTodosUserForeignKey.hx",
  "test_haxe/controllers/TodosHaxeRequestTest.hx",
  "test_haxe/models/TodoHaxeTest.hx",
  "client/TodoClient.hx",
];

// The abstracts of `TodoHooks` share the package `shared`, so each copy needs its own.
const hookTypes = /\b(CssClass|DomId|DataAttr|Selector|Href|StorageKey|ContentSlot|ComponentSlot|MetaName|MetaContent)\b/g;

function writeLargerApp(destination, copies = 9) {
  if (!(copies >= 1 && copies <= nouns.length)) throw new Error(`copies must be 1 to ${nouns.length}`);
  if (existsSync(destination) && readdirSync(destination).length > 0) throw new Error(`${destination} is not empty`);
  mkdirSync(destination, { recursive: true });
  cpSync(source, destination, { recursive: true });
  const names = nouns.slice(0, copies);
  names.forEach((noun, index) => {
    for (const file of boardFiles) writeCopy(destination, file, noun, index + 1);
  });
  edit(destination, "models/User.hx", (text) => insertBefore(text, "\t@:validates({presence: true, length: {minimum: 2}})", names.map((noun) => {
    const association = text.match(/\t@:hasMany[^\n]*\n\tpublic var todos:[^\n]*\n\n\t@:hasMany[^\n]*\n\tpublic var chatMessages:[^\n]*\n\n/);
    if (!association) throw new Error("the todoapp User model changed: no todos and chatMessages associations");
    return rename(association[0], noun);
  }).join("")));
  edit(destination, "routes/AppRoutes.hx", (text) => {
    const imports = lines(text, /^import (controllers\.(Todos|ChatMessages)Controller|models\.(Todo|ChatMessage));$/);
    const start = text.indexOf("\t\tresources(Todo,");
    const end = text.indexOf("\t\tresources(User,");
    if (imports.length !== 4 || start < 0 || end < start) throw new Error("the todoapp AppRoutes changed");
    const board = text.slice(start, end);
    const routed = insertBefore(text, "\t\tresources(User,", names.map((noun) => rename(board, noun)).join(""));
    return insertBefore(routed, "import rails.macros.RoutesDsl", names.map((noun) => rename(`${imports.join("\n")}\n`, noun)).join(""));
  });
  edit(destination, "routes/Routes.hx", (text) => {
    const helpers = text.split("\n\n").filter((block) => /@:native\("[a-z_]*(todo|chat)/.test(block)).join("\n\n").replace(/^extern class[^\n]*\n/m, "");
    return insertBefore(text, "\t@:native(\"new_user_session_path\")", names.map((noun) => `${rename(helpers, noun)}\n\n`).join(""));
  });
  writeFileSync(join(destination, "client", "AppClient.hx"), [
    "package client;",
    "",
    "class AppClient {",
    "\tpublic static function main():Void {",
    ...["Todo", ...names].map((noun) => `\t\t${noun}Client.main();`),
    "\t}",
    "}",
    "",
  ].join("\n"));
  return destination;
}

function writeCopy(destination, file, noun, number) {
  let text = readFileSync(join(source, file), "utf8");
  if (file === "migrations/CreateTodos.hx") {
    // The `users` table exists once.
    const table = /\t\tCreateTable\("users"[\s\S]*?\n\t\t\}\),\n/;
    if (!table.test(text)) throw new Error("the todoapp CreateTodos migration changed");
    text = text.replace(table, "");
  }
  text = text.replace(/timestamp: "202601010{4}/, `timestamp: "202601${String(number + 1).padStart(2, "0")}0000`);
  if (/^shared\/.*Hooks\.hx$/.test(file)) text = text.replace(hookTypes, `${noun}$1`);
  const target = join(destination, rename(file, noun));
  mkdirSync(dirname(target), { recursive: true });
  writeFileSync(target, rename(text, noun));
}

function rename(text, noun) {
  const lower = noun.toLowerCase();
  return text
    .replace(/Todoapp|todoapp/g, (word) => `\0${word[0]}\0`)
    .replace(/ChatRoom/g, `${noun}Room`)
    .replace(/Chat(?=[A-Z])/g, `${noun}Chat`)
    .replace(/chat(?=[A-Z])/g, `${lower}Chat`)
    .replace(/chat(?=[_-])/g, `${lower}_chat`)
    .replace(/Todo/g, noun)
    .replace(/todo/g, lower)
    .replace(/\bPriority\b/g, `${noun}Priority`)
    .replace(/Priority\.hx$/, `${noun}Priority.hx`)
    .replace(new RegExp(`${noun}${noun}Priority`, "g"), `${noun}Priority`)
    .replace(/\0([Tt])\0/g, "$1odoapp");
}

function edit(destination, file, change) {
  const path = join(destination, file);
  writeFileSync(path, change(readFileSync(path, "utf8")));
}

function insertBefore(text, marker, added) {
  const at = text.indexOf(marker);
  if (at < 0) throw new Error(`the todoapp source has no line ${marker.trim()}`);
  return text.slice(0, at) + added + text.slice(at);
}

function lines(text, pattern) {
  return text.split("\n").filter((line) => pattern.test(line));
}

module.exports = { writeLargerApp };

if (require.main === module) {
  const [directory, copies] = process.argv.slice(2);
  if (!directory) {
    console.error("usage: node scripts/benchmark/larger-app.js <directory> [copies]");
    process.exit(1);
  }
  writeLargerApp(resolve(directory), copies === undefined ? undefined : Number(copies));
  let files = 0;
  const count = (path) => readdirSync(path).forEach((name) => {
    const child = join(path, name);
    if (statSync(child).isDirectory()) count(child);
    else if (name.endsWith(".hx")) files += 1;
  });
  count(resolve(directory));
  console.log(`[larger-app] wrote ${files} Haxe modules to ${directory}`);
}
