#!/usr/bin/env node

const { existsSync, mkdirSync, readFileSync, rmSync, writeFileSync } = require("node:fs");
const { join, resolve } = require("node:path");
const { reflaxeCandidates, spawnSyncBounded: spawnSync } = require("./lib/haxe-compile");

const root = resolve(__dirname, "..", "..");
const outputDir = join(root, "test", ".generated", "routes_dsl");
const sourceDir = join(root, "test", ".generated", "routes_dsl_src");
const invalidSourceDir = join(root, "test", ".generated", "routes_dsl_invalid_src");
const invalidOutputDir = join(root, "test", ".generated", "routes_dsl_invalid_out");
const uncheckedSourceDir = join(root, "test", ".generated", "routes_dsl_unchecked_src");
const uncheckedOutputDir = join(root, "test", ".generated", "routes_dsl_unchecked_out");
const collisionSourceDir = join(root, "test", ".generated", "routes_dsl_collision_src");
const collisionOutputDir = join(root, "test", ".generated", "routes_dsl_collision_out");
const duplicateRoutesSourceDir = join(root, "test", ".generated", "routes_dsl_duplicate_src");
const duplicateRoutesOutputDir = join(root, "test", ".generated", "routes_dsl_duplicate_out");
// A working directory that does not contain the route source, like an app that
// compiles shared Haxe sources from a sibling directory.
const foreignCwd = join(root, "test", ".generated", "routes_dsl_foreign_cwd");
const foreignCwdOutputDir = join(foreignCwd, "out");

rmSync(outputDir, { force: true, recursive: true });
rmSync(sourceDir, { force: true, recursive: true });
rmSync(invalidSourceDir, { force: true, recursive: true });
rmSync(invalidOutputDir, { force: true, recursive: true });
rmSync(uncheckedSourceDir, { force: true, recursive: true });
rmSync(uncheckedOutputDir, { force: true, recursive: true });
rmSync(collisionSourceDir, { force: true, recursive: true });
rmSync(collisionOutputDir, { force: true, recursive: true });
rmSync(duplicateRoutesSourceDir, { force: true, recursive: true });
rmSync(duplicateRoutesOutputDir, { force: true, recursive: true });
rmSync(foreignCwd, { force: true, recursive: true });

writeValidFixture();
compileWithFirstAvailableReflaxe(sourceDir, outputDir, "RouteDslSmokeMain");
// Recompile into the same output root to prove the compiler manifest/header
// ownership path allows safe rewrites of Haxe-owned route artifacts.
compileWithFirstAvailableReflaxe(sourceDir, outputDir, "RouteDslSmokeMain");

const routes = readFileSync(join(outputDir, "config", "routes.rb"), "utf8");
const routeManifest = JSON.parse(readFileSync(join(outputDir, ".railshx", "routes.haxe.json"), "utf8"));

// The route manifest is a committed review artifact: its source positions must
// not carry the machine-local checkout path, even when the compiler runs from a
// directory that does not contain the source (haxe_ruby-fj0j.12).
mkdirSync(foreignCwd, { recursive: true });
compileWithFirstAvailableReflaxe(sourceDir, foreignCwdOutputDir, "RouteDslSmokeMain", false, [], foreignCwd);
const foreignCwdManifestText = readFileSync(join(foreignCwdOutputDir, ".railshx", "routes.haxe.json"), "utf8");
const foreignCwdPositions = JSON.parse(foreignCwdManifestText).declarations.map((declaration) => declaration.position);
const badForeignCwdPositions = foreignCwdPositions.filter((position) => !/^routes\/AppRoutes\.hx:\d+-\d+$/.test(position));
if (foreignCwdPositions.length === 0 || badForeignCwdPositions.length > 0 || foreignCwdManifestText.includes(root)) {
  console.error("[routes-dsl] Expected class-path-relative route positions when compiling outside the source tree.");
  console.error(badForeignCwdPositions.join("\n"));
  process.exit(1);
}
const ownershipManifest = JSON.parse(readFileSync(join(outputDir, ".railshx", "manifest.json"), "utf8"));
run("ruby", ["-c", join(outputDir, "config", "routes.rb")]);
if (routeManifest.source !== "routes.AppRoutes" || routeManifest.class !== "routes.AppRoutes" || routeManifest.output !== "config/routes.rb") {
  console.error("[routes-dsl] route manifest did not record source/class/output metadata.");
  process.exit(1);
}
if (!routeManifest.declarations.some((decl) => decl.kind === "defaults" && decl.children?.[0]?.kind === "constraints")) {
  console.error("[routes-dsl] route manifest did not record nested defaults/constraints declarations.");
  process.exit(1);
}
const deviseDecl = routeManifest.declarations.find((decl) => decl.kind === "deviseFor");
if (
  !deviseDecl
  || deviseDecl.resource !== "users"
  || deviseDecl.expectedMapping?.name !== "user"
  || deviseDecl.expectedMapping?.className !== "User"
  || deviseDecl.expectedMapping?.path !== "users"
  || deviseDecl.contract?.type !== "app.auth.UserAuth"
  || deviseDecl.contract?.field !== "scope"
  || deviseDecl.contract?.schema !== 1
) {
  console.error("[routes-dsl] route manifest did not record the DeviseHx deviseFor semantic contract.");
  process.exit(1);
}
const adminNamespaceTargets = (routeManifest.declarations.find((decl) => decl.kind === "namespace" && decl.name === "admin")?.children ?? [])
  .map((decl) => decl.target);
if (JSON.stringify(adminNamespaceTargets) !== JSON.stringify(["admin/posts#audit", "admin/legacy/reports#index"])) {
  console.error(`[routes-dsl] route manifest must record absolute targets inside namespace :admin, got ${JSON.stringify(adminNamespaceTargets)}.`);
  process.exit(1);
}
const adminDeviseDecls = routeManifest.declarations.filter((decl) => decl.kind === "deviseFor" && decl.resource === "admins");
if (
  adminDeviseDecls.length !== 2
  || !adminDeviseDecls.some((decl) => JSON.stringify(decl.options) === JSON.stringify({ only: ["sessions"] }))
  || !adminDeviseDecls.some((decl) => JSON.stringify(decl.options) === JSON.stringify({ skip: ["sessions"] }))
) {
  console.error("[routes-dsl] route manifest did not record typed DeviseHx only/skip split mappings.");
  process.exit(1);
}
for (const [output, kind] of [
  ["config/routes.rb", "rails_config"],
  [".railshx/routes.haxe.json", "route_manifest"],
]) {
  const entry = ownershipManifest.outputs.find((candidate) => candidate.output === output);
  if (!entry || entry.kind !== kind || entry.source !== "@:railsRoutes routes.AppRoutes" || !entry.sha256) {
    console.error(`[routes-dsl] ownership manifest missing expected ${output} ${kind} entry.`);
    process.exit(1);
  }
}
for (const expected of [
  "# Generated by RailsHx from @:railsRoutes.",
  "# Source: routes.AppRoutes",
  "devise_for :users",
  "devise_for :admins, only: [:sessions]",
  "devise_for :admins, skip: [:sessions]",
  'root "posts#index"',
  'get "posts/archive", to: "posts#archive", as: :archived_posts',
  'post "posts", to: "posts#create"',
  'patch "posts/:id", to: "posts#update", as: :patch_post',
  'put "posts/:id", to: "posts#update"',
  'delete "posts/:id", to: "posts#destroy", as: :delete_post',
  'options "posts/options", to: "posts#options"',
  'head "posts/ping", to: "posts#head_check", as: :post_ping',
  'match "posts/search", to: "posts#search", via: [:get, :post], as: :post_search',
  'get "photos(/:id)", to: "posts#show_optional", as: :photo_display',
  'get "files/*path", to: "posts#file", as: :file',
  'get "legacy/posts/:id", to: "legacy/posts#show", as: :legacy_post',
  'mount Sidekiq::Web => "/sidekiq", as: :sidekiq',
  'defaults format: "json" do',
  '  constraints id: /[0-9]+/ do',
  '    get "numeric_posts/:id", to: "posts#show", as: :numeric_post',
  // `controller:` is printed only when it differs from the resource name,
  // which is the controller Rails picks for `resources` by default.
  'resources :posts, except: [:destroy], param: :slug do',
  "  collection do",
  '    get "archived", to: "posts#archive", as: :archived_collection',
  "  member do",
  '    patch "publish", to: "posts#publish", as: :publish_post',
  'resources :draft_posts, controller: "posts", only: [:new]',
  'resources :legacy_posts, controller: "posts", only: [:index]',
  'resource :profile, controller: "profiles", only: [:show, :update]',
  'resource :legacy_profile, controller: "profiles", only: [:show]',
  "namespace :admin do",
  // Targets are printed relative to the enclosing Rails module: inside
  // `namespace :admin`, "posts" is Admin::PostsController, and "/health"
  // escapes `module: "api"` to the top-level HealthController.
  '  get "posts/audit", to: "posts#audit", as: :admin_post_audit',
  // An externalTo literal prints as written; Rails reads it relative to the
  // namespace (Admin::Legacy::ReportsController). The manifest check below
  // requires the absolute form that `rails routes` reports.
  '  get "reports", to: "legacy/reports#index", as: :admin_legacy_reports',
  'scope "/api", module: "api", as: :api do',
  '  get "status", to: "/health#show", as: :status',
  'controller "health" do',
  '  get "up", to: "health#show", as: :health',
]) {
  if (!routes.includes(expected)) {
    console.error(`[routes-dsl] generated config/routes.rb missing expected line: ${expected}`);
    process.exit(1);
  }
}

// A model resource is the model's route key relative to the enclosing
// `namespace` or `scope as:` (haxe_ruby-5ef1.41). Rails prefixes every route
// name with those `as:` names, and ActiveModel puts the model namespace in the
// route key (`Billing::Invoice` is `billing_invoices`). So `billing_invoices`
// prints as `invoices` inside `namespace :billing` and defines
// `billing_invoices`, not `billing_billing_invoices`. A model whose name has
// no prefix (`payments`), a model without a namespace (`BillingReport`, whose
// namespaced route key is `billing_billing_reports`), and a resource outside
// the namespace print as before.
for (const expected of [
  [
    "  namespace :billing do",
    '    resources :invoices, only: [:index]',
    '    resources :payments, controller: "invoices", only: [:index]',
    '    resources :billing_reports, controller: "invoices", only: [:index]',
    "  end",
  ].join("\n"),
  [
    '  scope "/accounts", as: :billing do',
    '    resources :invoices, controller: "billing/invoices", only: [:new]',
    "  end",
  ].join("\n"),
  '\n  resource :billing_invoice, controller: "billing/invoices", only: [:show]\n',
]) {
  if (!routes.includes(expected)) {
    console.error(`[routes-dsl] generated config/routes.rb missing the namespaced model resources:\n${expected}\n--- got ---\n${routes}`);
    process.exit(1);
  }
}
const billingResourceNames = (routeManifest.declarations.find((decl) => decl.kind === "namespace" && decl.name === "billing")?.children ?? [])
  .map((decl) => decl.name);
if (JSON.stringify(billingResourceNames) !== JSON.stringify(["invoices", "payments", "billing_reports"])) {
  console.error(`[routes-dsl] route manifest must record the resource names that config/routes.rb prints, got ${JSON.stringify(billingResourceNames)}.`);
  process.exit(1);
}

expectInvalidRouteDslFailure("missing routes field", [
  "package routes;",
  "",
  "@:railsRoutes",
  "class AppRoutes {}",
  "",
], "must declare `static final routes");

expectInvalidRouteDslFailure("non-static routes field", [
  "package routes;",
  "",
  "import controllers.PostsController;",
  "import rails.macros.RoutesDsl.*;",
  "",
  "@:railsRoutes",
  "class AppRoutes {",
  "\tfinal routes = {",
  "\t\troot(to(PostsController, index));",
  "\t};",
  "}",
  "",
], "routes field must be static");

expectInvalidRouteDslFailure("routes field non-block initializer", [
  "package routes;",
  "",
  "@:railsRoutes",
  "class AppRoutes {",
  "\tstatic final routes = \"not routes\";",
  "}",
  "",
], "routes must be a Haxe block");

expectInvalidRouteDslFailure("missing action", [
  "package routes;",
  "",
  "import controllers.PostsController;",
  "import rails.macros.RoutesDsl.*;",
  "",
  "@:railsRoutes",
  "class AppRoutes {",
  "\tstatic final routes = {",
  "\t\tget(\"broken\", to(PostsController, missingAction));",
  "\t};",
  "}",
  "",
], "missing controller action");

// A private Haxe method is a private Ruby method, which Rails never runs as an
// action, so a typed route to it fails at compile time (RHX2024).
const guardedControllerFile = {
  "controllers/GuardedController.hx": [
    "package controllers;",
    "",
    "@:railsController",
    "class GuardedController extends rails.action_controller.Base {",
    "\tstatic final lifecycle = [];",
    "",
    "\tpublic function index():Void {",
    "\t\trequireAdmin();",
    "\t}",
    "",
    "\tfunction requireAdmin():Void {}",
    "}",
    "",
  ],
};

expectInvalidRouteDslFailure("private action", [
  "package routes;",
  "",
  "import controllers.GuardedController;",
  "import rails.macros.RoutesDsl.*;",
  "",
  "@:railsRoutes",
  "class AppRoutes {",
  "\tstatic final routes = {",
  "\t\tget(\"guarded\", to(GuardedController, requireAdmin));",
  "\t};",
  "}",
  "",
], "[RHX2024] to names GuardedController.requireAdmin as a controller action, but the method is private.", guardedControllerFile);

expectInvalidRouteDslFailure("private only action", [
  "package routes;",
  "",
  "import controllers.GuardedController;",
  "import models.Post;",
  "import rails.macros.RoutesDsl.*;",
  "",
  "@:railsRoutes",
  "class AppRoutes {",
  "\tstatic final routes = {",
  "\t\tresources(Post, GuardedController, {only: [index, requireAdmin]});",
  "\t};",
  "}",
  "",
], "[RHX2024] resources only names GuardedController.requireAdmin as a controller action, but the method is private.", guardedControllerFile);

expectInvalidRouteDslFailure("invalid only action", [
  "package routes;",
  "",
  "import controllers.PostsController;",
  "import models.Post;",
  "import rails.macros.RoutesDsl.*;",
  "",
  "@:railsRoutes",
  "class AppRoutes {",
  "\tstatic final routes = {",
  "\t\tresources(Post, PostsController, {only: [missingAction]});",
  "\t};",
  "}",
  "",
], "resources only references missing controller action");

expectInvalidRouteDslFailure("invalid except action", [
  "package routes;",
  "",
  "import controllers.PostsController;",
  "import models.Post;",
  "import rails.macros.RoutesDsl.*;",
  "",
  "@:railsRoutes",
  "class AppRoutes {",
  "\tstatic final routes = {",
  "\t\tresources(Post, PostsController, {except: [missingAction]});",
  "\t};",
  "}",
  "",
], "resources except references missing controller action");

expectInvalidRouteDslFailure("conflicting only and except actions", [
  "package routes;",
  "",
  "import controllers.PostsController;",
  "import models.Post;",
  "import rails.macros.RoutesDsl.*;",
  "",
  "@:railsRoutes",
  "class AppRoutes {",
  "\tstatic final routes = {",
  "\t\tresources(Post, PostsController, {only: [index], except: [destroy]});",
  "\t};",
  "}",
  "",
], "cannot combine only and except");

expectInvalidRouteDslFailure("newAction without native new mapping", [
  "package routes;",
  "",
  "import models.Post;",
  "import rails.macros.RoutesDsl.*;",
  "",
  "@:railsController",
  "class PlainNewController extends rails.action_controller.Base {",
  "\tstatic final lifecycle = [];",
  "\tpublic function newAction():Void {}",
  "}",
  "",
  "@:railsRoutes",
  "class AppRoutes {",
  "\tstatic final routes = {",
  "\t\tresources(Post, PlainNewController, {only: [newAction]});",
  "\t};",
  "}",
  "",
], "must be annotated with @:native(\"new\")");

expectInvalidRouteDslFailure("bad option", [
  "package routes;",
  "",
  "import controllers.PostsController;",
  "import rails.macros.RoutesDsl.*;",
  "",
  "@:railsRoutes",
  "class AppRoutes {",
  "\tstatic final routes = {",
  "\t\tget(\"broken\", to(PostsController, index), {alias: routeName(\"bad\")});",
  "\t};",
  "}",
  "",
], "unsupported option");

expectInvalidRouteDslFailure("bad route name", [
  "package routes;",
  "",
  "import controllers.PostsController;",
  "import rails.macros.RoutesDsl.*;",
  "",
  "@:railsRoutes",
  "class AppRoutes {",
  "\tstatic final routes = {",
  "\t\tget(\"broken\", to(PostsController, index), {asName: routeName(\"BadName\")});",
  "\t};",
  "}",
  "",
], "snake_case literal");

expectInvalidRouteDslFailure("bad resource name", [
  "package routes;",
  "",
  "import controllers.PostsController;",
  "import rails.macros.RoutesDsl.*;",
  "",
  "@:railsRoutes",
  "class AppRoutes {",
  "\tstatic final routes = {",
  "\t\tresources(resourceName(\"LegacyPosts\"), PostsController, {only: [index]});",
  "\t};",
  "}",
  "",
], "snake_case literal");

expectInvalidRouteDslFailure("duplicate route alias", [
  "package routes;",
  "",
  "import controllers.PostsController;",
  "import models.Post;",
  "import rails.macros.RoutesDsl.*;",
  "",
  "@:railsRoutes",
  "class AppRoutes {",
  "\tstatic final routes = {",
  "\t\tget(\"posts/archive\", to(PostsController, archive), {asName: routeName(\"duplicate_posts\")});",
  "\t\tresources(Post, PostsController, {only: [index]}, {",
  "\t\t\tcollection({",
  "\t\t\t\tget(\"archived\", to(PostsController, archive), {asName: routeName(\"duplicate_posts\")});",
  "\t\t\t});",
  "\t\t});",
  "\t};",
  "}",
  "",
], "duplicate explicit route alias");

expectInvalidRouteDslFailure("top-level member", [
  "package routes;",
  "",
  "import controllers.PostsController;",
  "import rails.macros.RoutesDsl.*;",
  "",
  "@:railsRoutes",
  "class AppRoutes {",
  "\tstatic final routes = {",
  "\t\tmember({",
  "\t\t\tpatch(\"publish\", to(PostsController, publish));",
  "\t\t});",
  "\t};",
  "}",
  "",
], "member blocks must be nested");

expectInvalidRouteDslFailure("top-level collection", [
  "package routes;",
  "",
  "import controllers.PostsController;",
  "import rails.macros.RoutesDsl.*;",
  "",
  "@:railsRoutes",
  "class AppRoutes {",
  "\tstatic final routes = {",
  "\t\tcollection({",
  "\t\t\tget(\"archived\", to(PostsController, archive));",
  "\t\t});",
  "\t};",
  "}",
  "",
], "collection blocks must be nested");

expectInvalidRouteDslFailure("bad scope option", [
  "package routes;",
  "",
  "import controllers.HealthController;",
  "import rails.macros.RoutesDsl.*;",
  "",
  "@:railsRoutes",
  "class AppRoutes {",
  "\tstatic final routes = {",
  "\t\tscope(\"/api\", {module: \"api\"}, {",
  "\t\t\tget(\"status\", to(HealthController, show));",
  "\t\t});",
  "\t};",
  "}",
  "",
], "scope unsupported option");

expectInvalidRouteDslFailure("bad match verb", [
  "package routes;",
  "",
  "import controllers.PostsController;",
  "import rails.macros.RoutesDsl.*;",
  "",
  "@:railsRoutes",
  "class AppRoutes {",
  "\tstatic final routes = {",
  "\t\tmatch(\"broken\", to(PostsController, search), [GET, ALL]);",
  "\t};",
  "}",
  "",
], "unsupported HTTP verb");

expectInvalidRouteDslFailure("bad optional path", [
  "package routes;",
  "",
  "import controllers.PostsController;",
  "import rails.macros.RoutesDsl.*;",
  "",
  "@:railsRoutes",
  "class AppRoutes {",
  "\tstatic final routes = {",
  "\t\tget(\"photos(/:id\", to(PostsController, showOptional));",
  "\t};",
  "}",
  "",
], "unclosed optional segment");

expectInvalidRouteDslFailure("bad glob path", [
  "package routes;",
  "",
  "import controllers.PostsController;",
  "import rails.macros.RoutesDsl.*;",
  "",
  "@:railsRoutes",
  "class AppRoutes {",
  "\tstatic final routes = {",
  "\t\tget(\"files/*\", to(PostsController, file));",
  "\t};",
  "}",
  "",
], "path glob must have a name");

expectInvalidRouteDslFailure("bad external target", [
  "package routes;",
  "",
  "import rails.macros.RoutesDsl.*;",
  "",
  "@:railsRoutes",
  "class AppRoutes {",
  "\tstatic final routes = {",
  "\t\tget(\"legacy\", externalTo(\"../legacy#show\"));",
  "\t};",
  "}",
  "",
], "controller path must be a safe slash-separated Rails controller path");

expectInvalidRouteDslFailure("bad mounted constant", [
  "package routes;",
  "",
  "import rails.macros.RoutesDsl.*;",
  "",
  "@:railsRoutes",
  "class AppRoutes {",
  "\tstatic final routes = {",
  "\t\tmountExternal(rubyConst(\"sidekiq::Web\"), at(\"/sidekiq\"));",
  "\t};",
  "}",
  "",
], "safe Ruby constant path");

expectInvalidRouteDslFailure("anchored route regex", [
  "package routes;",
  "",
  "import controllers.PostsController;",
  "import rails.macros.RoutesDsl.*;",
  "",
  "@:railsRoutes",
  "class AppRoutes {",
  "\tstatic final routes = {",
  "\t\tconstraints({id: rx(\"^[0-9]+$\")}, {",
  "\t\t\tget(\"posts/:id\", to(PostsController, show));",
  "\t\t});",
  "\t};",
  "}",
  "",
], "regex constraints must not use anchors");

// A final unpaired backslash would escape the closing `/` of the emitted Ruby
// regex literal and pull the rest of the route line into the regex.
expectInvalidRouteDslFailure("route regex ending in a backslash", [
  "package routes;",
  "",
  "import controllers.PostsController;",
  "import rails.macros.RoutesDsl.*;",
  "",
  "@:railsRoutes",
  "class AppRoutes {",
  "\tstatic final routes = {",
  "\t\tconstraints({id: rx(\"[0-9]+\\\\\")}, {",
  "\t\t\tget(\"posts/:id\", to(PostsController, show));",
  "\t\t});",
  "\t};",
  "}",
  "",
], "regex must not end with an unpaired backslash");

expectInvalidRouteDslFailure("bad constraint key", [
  "package routes;",
  "",
  "import controllers.PostsController;",
  "import rails.macros.RoutesDsl.*;",
  "",
  "@:railsRoutes",
  "class AppRoutes {",
  "\tstatic final routes = {",
  "\t\tconstraints({BadKey: \"draft\"}, {",
  "\t\t\tget(\"posts/:id\", to(PostsController, show));",
  "\t\t});",
  "\t};",
  "}",
  "",
], "must be snake_case");

expectInvalidRouteDslFailure("unchecked raw route without define", [
  "package routes;",
  "",
  "import rails.macros.RoutesDsl.*;",
  "",
  "@:railsRoutes",
  "class AppRoutes {",
  "\tstatic final routes = {",
  "\t\tuncheckedRubyRoute(\"get \\\"legacy/*path\\\", to: \\\"legacy#show\\\"\");",
  "\t};",
  "}",
  "",
], "requires -D railshx_allow_unchecked_routes");

expectInvalidRouteDslFailure("deferred route concerns", [
  "package routes;",
  "",
  "import controllers.PostsController;",
  "import rails.macros.RoutesDsl.*;",
  "",
  "@:railsRoutes",
  "class AppRoutes {",
  "\tstatic final routes = {",
  "\t\tconcern(\"commentable\", {",
  "\t\t\tget(\"comments\", to(PostsController, index));",
  "\t\t});",
  "\t};",
  "}",
  "",
], "does not support Rails route concerns yet");

expectInvalidRouteDslFailure("deferred shallow resource option", [
  "package routes;",
  "",
  "import controllers.PostsController;",
  "import models.Post;",
  "import rails.macros.RoutesDsl.*;",
  "",
  "@:railsRoutes",
  "class AppRoutes {",
  "\tstatic final routes = {",
  "\t\tresources(Post, PostsController, {shallow: true});",
  "\t};",
  "}",
  "",
], "Shallow routes need resource expansion");

expectInvalidRouteDslFailure("deferred external route file", [
  "package routes;",
  "",
  "import rails.macros.RoutesDsl.*;",
  "",
  "@:railsRoutes",
  "class AppRoutes {",
  "\tstatic final routes = {",
  "\t\tdrawExternal(\"admin\");",
  "\t};",
  "}",
  "",
], "does not support external route files yet");

expectInvalidRouteDslFailure("deferred redirect route", [
  "package routes;",
  "",
  "import rails.macros.RoutesDsl.*;",
  "",
  "@:railsRoutes",
  "class AppRoutes {",
  "\tstatic final routes = {",
  "\t\tredirect(\"/old\", \"/new\");",
  "\t};",
  "}",
  "",
], "does not support redirect routes yet");

expectInvalidRouteDslFailure("deferred direct helper", [
  "package routes;",
  "",
  "import rails.macros.RoutesDsl.*;",
  "",
  "@:railsRoutes",
  "class AppRoutes {",
  "\tstatic final routes = {",
  "\t\tdirect(\"browse\", {});",
  "\t};",
  "}",
  "",
], "does not support direct route helpers yet");

expectInvalidRouteDslFailure("unimported companion route macro", [
  "package routes;",
  "",
  "import rails.macros.RoutesDsl.*;",
  "",
  "@:railsRoutes",
  "class AppRoutes {",
  "\tstatic final routes = {",
  "\t\tdeviseFor(resourceName(\"users\"));",
  "\t};",
  "}",
  "",
], "Unknown identifier : deviseFor");

expectInvalidRouteDslFailure("DeviseHx literal route resource", [
  "package routes;",
  "",
  "import devisehx.routes.DeviseRoutes;",
  "",
  "@:railsRoutes",
  "class AppRoutes {",
  "\tstatic final routes = {",
  "\t\tDeviseRoutes.deviseFor(\"users\");",
  "\t};",
  "}",
  "",
], "expects a direct generated Devise scope field");

expectInvalidRouteDslFailure("DeviseHx constructed scope", [
  "package routes;",
  "",
  "import devisehx.DeviseScope;",
  "import devisehx.RouteResource;",
  "import devisehx.ScopeName;",
  "import devisehx.routes.DeviseRoutes;",
  "import models.User;",
  "",
  "@:railsRoutes",
  "class AppRoutes {",
  "\tstatic final routes = {",
  "\t\tDeviseRoutes.deviseFor(DeviseScope.of(ScopeName.named(\"user\"), RouteResource.named(\"users\"), User));",
  "\t};",
  "}",
  "",
], "runtime values, locals, function calls, and constructed scopes cannot be inspected safely");

expectInvalidRouteDslFailure("DeviseHx unsupported option", [
  "package routes;",
  "",
  "import app.auth.UserAuth;",
  "import devisehx.routes.DeviseRoutes;",
  "",
  "@:railsRoutes",
  "class AppRoutes {",
  "\tstatic final routes = {",
  "\t\tDeviseRoutes.deviseFor(UserAuth.scope, {path: \"account\"});",
  "\t};",
  "}",
  "",
], "unsupported option \"path\"");

expectInvalidRouteDslFailure("DeviseHx string route group", [
  "package routes;",
  "",
  "import app.auth.UserAuth;",
  "import devisehx.routes.DeviseRoutes;",
  "",
  "@:railsRoutes",
  "class AppRoutes {",
  "\tstatic final routes = {",
  "\t\tDeviseRoutes.deviseFor(UserAuth.scope, {only: [\"sessions\"]});",
  "\t};",
  "}",
  "",
], "entries must be DeviseRouteGroup enum tokens");

expectInvalidRouteDslFailure("DeviseHx combines only and skip", [
  "package routes;",
  "",
  "import app.auth.UserAuth;",
  "import devisehx.routes.DeviseRouteGroup.*;",
  "import devisehx.routes.DeviseRoutes;",
  "",
  "@:railsRoutes",
  "class AppRoutes {",
  "\tstatic final routes = {",
  "\t\tDeviseRoutes.deviseFor(UserAuth.scope, {only: [Sessions], skip: [Passwords]});",
  "\t};",
  "}",
  "",
], "cannot combine only and skip");

expectInvalidRouteDslFailure("DeviseHx missing metadata", [
  "package routes;",
  "",
  "import app.auth.PlainAuth;",
  "import devisehx.routes.DeviseRoutes;",
  "",
  "@:railsRoutes",
  "class AppRoutes {",
  "\tstatic final routes = {",
  "\t\tDeviseRoutes.deviseFor(PlainAuth.scope);",
  "\t};",
  "}",
  "",
], "expected a generated DeviseHx route contract");

expectInvalidRouteDslFailure("DeviseHx non-authorable adopted route", [
  "package routes;",
  "",
  "import app.auth.NonAuthorableAuth;",
  "import devisehx.routes.DeviseRoutes;",
  "",
  "@:railsRoutes",
  "class AppRoutes {",
  "\tstatic final routes = {",
  "\t\tDeviseRoutes.deviseFor(NonAuthorableAuth.scope);",
  "\t};",
  "}",
  "",
], "existing devise_for uses unsupported options; keep this route Rails-owned");

expectInvalidRouteDslFailure("DeviseHx nested route", [
  "package routes;",
  "",
  "import app.auth.UserAuth;",
  "import devisehx.routes.DeviseRoutes;",
  "import rails.macros.RoutesDsl.*;",
  "",
  "@:railsRoutes",
  "class AppRoutes {",
  "\tstatic final routes = {",
  "\t\tscope(\"/auth\", {moduleName: \"auth\"}, {",
  "\t\t\tDeviseRoutes.deviseFor(UserAuth.scope);",
  "\t\t});",
  "\t};",
  "}",
  "",
], "Devise route must be declared at the top level");

expectInvalidRouteDslFailure("DeviseHx duplicate mapping", [
  "package routes;",
  "",
  "import app.auth.UserAuth;",
  "import devisehx.routes.DeviseRoutes;",
  "",
  "@:railsRoutes",
  "class AppRoutes {",
  "\tstatic final routes = {",
  "\t\tDeviseRoutes.deviseFor(UserAuth.scope);",
  "\t\tDeviseRoutes.deviseFor(UserAuth.scope);",
  "\t};",
  "}",
  "",
], "duplicate Devise route group \"user\" requires every declaration to opt into splitting");

expectInvalidRouteDslFailure("DeviseHx duplicate split group", [
  "package routes;",
  "",
  "import app.auth.UserAuth;",
  "import devisehx.routes.DeviseRouteGroup.*;",
  "import devisehx.routes.DeviseRoutes;",
  "",
  "@:railsRoutes",
  "class AppRoutes {",
  "\tstatic final routes = {",
  "\t\tDeviseRoutes.deviseFor(UserAuth.scope, {only: [Sessions]});",
  "\t\tDeviseRoutes.deviseFor(UserAuth.scope, {only: [Sessions]});",
  "\t};",
  "}",
  "",
], "duplicate Devise route group \"user\" repeats the same declaration");

expectRouteOutputCollisionFailure();
expectDuplicateRoutesOutputFailure();

writeUncheckedFixture();
compileWithFirstAvailableReflaxe(uncheckedSourceDir, uncheckedOutputDir, "UncheckedRouteDslMain", false, [
  "railshx_allow_unchecked_routes",
]);
const uncheckedRoutes = readFileSync(join(uncheckedOutputDir, "config", "routes.rb"), "utf8");
const uncheckedRouteManifest = JSON.parse(readFileSync(join(uncheckedOutputDir, ".railshx", "routes.haxe.json"), "utf8"));
run("ruby", ["-c", join(uncheckedOutputDir, "config", "routes.rb")]);
if (!uncheckedRoutes.includes('get "legacy/*path", to: "legacy#show"')) {
  console.error("[routes-dsl] unchecked raw route output missing expected raw Rails line.");
  process.exit(1);
}
const opaqueRawRoute = uncheckedRouteManifest.declarations.find((decl) => decl.kind === "rawRuby");
if (!opaqueRawRoute || opaqueRawRoute.opaque !== true || !opaqueRawRoute.lineSha256) {
  console.error("[routes-dsl] unchecked raw route was not marked opaque in the route manifest.");
  process.exit(1);
}

console.log("[routes-dsl] OK");

function writeValidFixture() {
  mkdirSync(join(sourceDir, "app", "auth"), { recursive: true });
  mkdirSync(join(sourceDir, "controllers"), { recursive: true });
  mkdirSync(join(sourceDir, "models"), { recursive: true });
  mkdirSync(join(sourceDir, "routes"), { recursive: true });
  writeCommonTypes(sourceDir);
  writeNamespacedModelTypes(sourceDir);
  writeFileSync(join(sourceDir, "RouteDslSmokeMain.hx"), [
    "import routes.AppRoutes;",
    "",
    "class RouteDslSmokeMain {",
    "\tstatic function main() {",
    "\t\tvar routes:Class<AppRoutes> = null;",
    "\t\tSys.println(routes != null);",
    "\t}",
    "}",
    "",
  ].join("\n"));
  writeFileSync(join(sourceDir, "routes", "AppRoutes.hx"), [
    "package routes;",
    "",
    "import controllers.PostsController;",
    "import controllers.ProfilesController;",
    "import controllers.HealthController;",
    "import controllers.admin.PostsController as AdminPostsController;",
    "import controllers.billing.InvoicesController as BillingInvoicesController;",
    "import app.auth.AdminAuth;",
    "import app.auth.UserAuth;",
    "import devisehx.routes.DeviseRouteGroup.*;",
    "import devisehx.routes.DeviseRoutes;",
    "import models.BillingReport;",
    "import models.Post;",
    "import models.Profile;",
    "import models.billing.Invoice as BillingInvoice;",
    "import models.billing.Payment as BillingPayment;",
    "import rails.macros.RoutesDsl.*;",
    "",
    "@:railsRoutes",
    "class AppRoutes {",
    "\tstatic final routes = {",
    "\t\tDeviseRoutes.deviseFor(UserAuth.scope);",
    "\t\tDeviseRoutes.deviseFor(AdminAuth.scope, {only: [Sessions]});",
    "\t\tDeviseRoutes.deviseFor(AdminAuth.scope, {skip: [Sessions]});",
    "\t\troot(to(PostsController, index));",
    "\t\tget(\"posts/archive\", to(PostsController, archive), {asName: routeName(\"archived_posts\")});",
    "\t\tpost(\"posts\", to(PostsController, create));",
    "\t\tpatch(\"posts/:id\", to(PostsController, update), {asName: routeName(\"patch_post\")});",
    "\t\tput(\"posts/:id\", to(PostsController, update));",
    "\t\tdelete(\"posts/:id\", to(PostsController, destroy), {asName: routeName(\"delete_post\")});",
    "\t\toptions(\"posts/options\", to(PostsController, options));",
    "\t\thead(\"posts/ping\", to(PostsController, headCheck), {asName: routeName(\"post_ping\")});",
    "\t\tmatch(\"posts/search\", to(PostsController, search), [GET, POST], {asName: routeName(\"post_search\")});",
    "\t\tget(\"photos(/:id)\", to(PostsController, showOptional), {asName: routeName(\"photo_display\")});",
    "\t\tget(\"files/*path\", to(PostsController, file), {asName: routeName(\"file\")});",
    "\t\tget(\"legacy/posts/:id\", externalTo(\"legacy/posts#show\"), {asName: routeName(\"legacy_post\")});",
    "\t\tmountExternal(rubyConst(\"Sidekiq::Web\"), at(\"/sidekiq\"), {asName: routeName(\"sidekiq\")});",
    "\t\tdefaults({format: \"json\"}, {",
    "\t\t\tconstraints({id: rx(\"[0-9]+\")}, {",
    "\t\t\t\tget(\"numeric_posts/:id\", to(PostsController, show), {asName: routeName(\"numeric_post\")});",
    "\t\t\t});",
    "\t\t});",
    "\t\tresources(Post, PostsController, {except: [destroy], param: paramName(\"slug\")}, {",
    "\t\t\tcollection({",
    "\t\t\t\tget(\"archived\", to(PostsController, archive), {asName: routeName(\"archived_collection\")});",
    "\t\t\t});",
    "\t\t\tmember({",
    "\t\t\t\tpatch(\"publish\", to(PostsController, publish), {asName: routeName(\"publish_post\")});",
    "\t\t\t});",
    "\t\t});",
    "\t\tresources(resourceName(\"draft_posts\"), PostsController, {only: [newAction]});",
    "\t\tresources(resourceName(\"legacy_posts\"), PostsController, {only: [index]});",
    "\t\tresource(Profile, ProfilesController, {only: [show, update]});",
    "\t\tresource(resourceName(\"legacy_profile\"), ProfilesController, {only: [show]});",
    "\t\tnamespace(\"admin\", {",
    "\t\t\tget(\"posts/audit\", to(AdminPostsController, audit), {asName: routeName(\"admin_post_audit\")});",
    "\t\t\tget(\"reports\", externalTo(\"legacy/reports#index\"), {asName: routeName(\"admin_legacy_reports\")});",
    "\t\t});",
    "\t\tscope(\"/api\", {moduleName: \"api\", asName: routeName(\"api\")}, {",
    "\t\t\tget(\"status\", to(HealthController, show), {asName: routeName(\"status\")});",
    "\t\t});",
    "\t\tcontroller(HealthController, {",
    "\t\t\tget(\"up\", to(HealthController, show), {asName: routeName(\"health\")});",
    "\t\t});",
    // One controller serves these resources to keep the fixture small.
    "\t\tnamespace(\"billing\", {",
    "\t\t\tresources(BillingInvoice, BillingInvoicesController, {only: [index]});",
    "\t\t\tresources(BillingPayment, BillingInvoicesController, {only: [index]});",
    "\t\t\tresources(BillingReport, BillingInvoicesController, {only: [index]});",
    "\t\t});",
    "\t\tscope(\"/accounts\", {asName: routeName(\"billing\")}, {",
    "\t\t\tresources(BillingInvoice, BillingInvoicesController, {only: [newAction]});",
    "\t\t});",
    "\t\tresource(BillingInvoice, BillingInvoicesController, {only: [show]});",
    "\t};",
    "}",
    "",
  ].join("\n"));
}

// Models for the namespaced resource names (haxe_ruby-5ef1.41). `Invoice` has
// the table that `rails generate model billing/invoice` makes; `Payment` keeps
// the RailsHx default table (`payments`); `BillingReport` has no namespace.
function writeNamespacedModelTypes(baseDir) {
  mkdirSync(join(baseDir, "controllers", "billing"), { recursive: true });
  mkdirSync(join(baseDir, "models", "billing"), { recursive: true });
  writeFileSync(join(baseDir, "controllers", "billing", "InvoicesController.hx"), [
    "package controllers.billing;",
    "",
    "@:railsController",
    "class InvoicesController extends rails.action_controller.Base {",
    "\tstatic final lifecycle = [];",
    "",
    "\tpublic function index():Void {}",
    "\tpublic function show():Void {}",
    "\t@:native(\"new\") public function newAction():Void {}",
    "}",
    "",
  ].join("\n"));
  writeFileSync(join(baseDir, "models", "billing", "Invoice.hx"), [
    "package models.billing;",
    "",
    "@:railsModel(\"billing_invoices\")",
    "class Invoice extends rails.active_record.Base<Invoice> {}",
    "",
  ].join("\n"));
  writeFileSync(join(baseDir, "models", "billing", "Payment.hx"), [
    "package models.billing;",
    "",
    "@:railsModel",
    "class Payment extends rails.active_record.Base<Payment> {}",
    "",
  ].join("\n"));
  writeFileSync(join(baseDir, "models", "BillingReport.hx"), [
    "package models;",
    "",
    "@:railsModel(\"billing_reports\")",
    "class BillingReport extends rails.active_record.Base<BillingReport> {}",
    "",
  ].join("\n"));
}

function writeUncheckedFixture() {
  mkdirSync(join(uncheckedSourceDir, "routes"), { recursive: true });
  writeFileSync(join(uncheckedSourceDir, "UncheckedRouteDslMain.hx"), [
    "import routes.AppRoutes;",
    "",
    "class UncheckedRouteDslMain {",
    "\tstatic function main() {",
    "\t\tvar routes:Class<AppRoutes> = null;",
    "\t\tSys.println(routes != null);",
    "\t}",
    "}",
    "",
  ].join("\n"));
  writeFileSync(join(uncheckedSourceDir, "routes", "AppRoutes.hx"), [
    "package routes;",
    "",
    "import rails.macros.RoutesDsl.*;",
    "",
    "@:railsRoutes",
    "class AppRoutes {",
    "\tstatic final routes = {",
    "\t\tuncheckedRubyRoute(\"get \\\"legacy/*path\\\", to: \\\"legacy#show\\\"\");",
    "\t};",
    "}",
    "",
  ].join("\n"));
}

function expectRouteOutputCollisionFailure() {
  mkdirSync(join(collisionSourceDir, "controllers"), { recursive: true });
  mkdirSync(join(collisionSourceDir, "routes"), { recursive: true });
  writeCommonTypes(collisionSourceDir);
  writeFileSync(join(collisionSourceDir, "RouteCollisionMain.hx"), [
    "import routes.AppRoutes;",
    "",
    "class RouteCollisionMain {",
    "\tstatic function main() {",
    "\t\tvar routes:Class<AppRoutes> = null;",
    "\t\tSys.println(routes != null);",
    "\t}",
    "}",
    "",
  ].join("\n"));
  writeFileSync(join(collisionSourceDir, "routes", "AppRoutes.hx"), [
    "package routes;",
    "",
    "import controllers.PostsController;",
    "import rails.macros.RoutesDsl.*;",
    "",
    "@:railsRoutes",
    "class AppRoutes {",
    "\tstatic final routes = {",
    "\t\troot(to(PostsController, index));",
    "\t};",
    "}",
    "",
  ].join("\n"));
  mkdirSync(join(collisionOutputDir, "config"), { recursive: true });
  writeFileSync(join(collisionOutputDir, "config", "routes.rb"), "Rails.application.routes.draw do\n  get \"handwritten\", to: \"legacy#show\"\nend\n");
  const result = compileWithFirstAvailableReflaxe(collisionSourceDir, collisionOutputDir, "RouteCollisionMain", true);
  if (result.status === 0) {
    console.error("[routes-dsl] route output collision compiled successfully.");
    process.exit(1);
  }
  const output = `${result.stdout}\n${result.stderr}`;
  if (!output.includes("refuses to overwrite non-owned Rails artifact config/routes.rb")) {
    console.error("[routes-dsl] route output collision did not fail with the expected ownership diagnostic.");
    process.stdout.write(result.stdout);
    process.stderr.write(result.stderr);
    process.exit(1);
  }
}

function expectDuplicateRoutesOutputFailure() {
  mkdirSync(join(duplicateRoutesSourceDir, "controllers"), { recursive: true });
  mkdirSync(join(duplicateRoutesSourceDir, "routes"), { recursive: true });
  writeCommonTypes(duplicateRoutesSourceDir);
  writeFileSync(join(duplicateRoutesSourceDir, "DuplicateRoutesMain.hx"), [
    "import routes.AppRoutes;",
    "import routes.AdminRoutes;",
    "",
    "class DuplicateRoutesMain {",
    "\tstatic function main() {",
    "\t\t// The imports compile both route classes; neither has a Ruby constant.",
    "\t}",
    "}",
    "",
  ].join("\n"));
  for (const [name, action] of [["AppRoutes", "index"], ["AdminRoutes", "archive"]]) {
    writeFileSync(join(duplicateRoutesSourceDir, "routes", `${name}.hx`), [
      "package routes;",
      "",
      "import controllers.PostsController;",
      "import rails.macros.RoutesDsl.*;",
      "",
      "@:railsRoutes",
      `class ${name} {`,
      "\tstatic final routes = {",
      `\t\troot(to(PostsController, ${action}));`,
      "\t};",
      "}",
      "",
    ].join("\n"));
  }
  const result = compileWithFirstAvailableReflaxe(duplicateRoutesSourceDir, duplicateRoutesOutputDir, "DuplicateRoutesMain", true);
  if (result.status === 0) {
    console.error("[routes-dsl] duplicate @:railsRoutes classes compiled successfully.");
    process.exit(1);
  }
  const output = `${result.stdout}\n${result.stderr}`;
  if (!output.includes("emits duplicate route file config/routes.rb")) {
    console.error("[routes-dsl] duplicate @:railsRoutes classes did not fail with the expected diagnostic.");
    process.stdout.write(result.stdout);
    process.stderr.write(result.stderr);
    process.exit(1);
  }
}

function writeCommonTypes(baseDir) {
  mkdirSync(join(baseDir, "app", "auth"), { recursive: true });
  mkdirSync(join(baseDir, "controllers"), { recursive: true });
  mkdirSync(join(baseDir, "controllers", "admin"), { recursive: true });
  mkdirSync(join(baseDir, "models"), { recursive: true });
  writeFileSync(join(baseDir, "controllers", "PostsController.hx"), [
    "package controllers;",
    "",
    "@:railsController",
    "class PostsController extends rails.action_controller.Base {",
    "\tstatic final lifecycle = [];",
    "",
    "\tpublic function index():Void {}",
    "\tpublic function show():Void {}",
    "\t@:native(\"new\") public function newAction():Void {}",
    "\tpublic function edit():Void {}",
    "\tpublic function create():Void {}",
    "\tpublic function update():Void {}",
    "\tpublic function destroy():Void {}",
    "\tpublic function archive():Void {}",
    "\tpublic function publish():Void {}",
    "\tpublic function options():Void {}",
    "\tpublic function headCheck():Void {}",
    "\tpublic function search():Void {}",
    "\tpublic function showOptional():Void {}",
    "\tpublic function file():Void {}",
    "}",
    "",
  ].join("\n"));
  writeFileSync(join(baseDir, "controllers", "ProfilesController.hx"), [
    "package controllers;",
    "",
    "@:railsController",
    "class ProfilesController extends rails.action_controller.Base {",
    "\tstatic final lifecycle = [];",
    "",
    "\tpublic function show():Void {}",
    "\tpublic function update():Void {}",
    "}",
    "",
  ].join("\n"));
  writeFileSync(join(baseDir, "controllers", "HealthController.hx"), [
    "package controllers;",
    "",
    "@:railsController",
    "class HealthController extends rails.action_controller.Base {",
    "\tstatic final lifecycle = [];",
    "",
    "\tpublic function show():Void {}",
    "}",
    "",
  ].join("\n"));
  writeFileSync(join(baseDir, "controllers", "admin", "PostsController.hx"), [
    "package controllers.admin;",
    "",
    "@:railsController",
    "class PostsController extends rails.action_controller.Base {",
    "\tstatic final lifecycle = [];",
    "",
    "\tpublic function audit():Void {}",
    "}",
    "",
  ].join("\n"));
  writeFileSync(join(baseDir, "models", "Post.hx"), [
    "package models;",
    "",
    "@:railsModel(\"posts\")",
    "class Post extends rails.active_record.Base<Post> {}",
    "",
  ].join("\n"));
  writeFileSync(join(baseDir, "models", "Profile.hx"), [
    "package models;",
    "",
    "@:railsModel(\"profiles\")",
    "class Profile extends rails.active_record.Base<Profile> {}",
    "",
  ].join("\n"));
  writeFileSync(join(baseDir, "models", "User.hx"), [
    "package models;",
    "",
    "@:railsModel(\"users\")",
    "class User extends rails.active_record.Base<User> {}",
    "",
  ].join("\n"));
  writeFileSync(join(baseDir, "models", "Admin.hx"), [
    "package models;",
    "",
    "@:railsModel(\"admins\")",
    "class Admin extends rails.active_record.Base<Admin> {}",
    "",
  ].join("\n"));
  writeFileSync(join(baseDir, "app", "auth", "UserAuth.hx"), [
    "package app.auth;",
    "",
    "import devisehx.DeviseScope;",
    "import devisehx.RouteResource;",
    "import devisehx.ScopeName;",
    "import models.User;",
    "",
    "// Generated DeviseHx contracts carry compiler-readable route metadata.",
    "// DeviseRoutes.deviseFor reads this field identity at macro time and emits",
    "// normal Rails `devise_for :users` without evaluating runtime scope values.",
    "@:rubyNoEmit",
    "final class UserAuth {",
    "\t@:deviseHxRoute({schema: 1, routeAuthorable: true, resource: \"users\", mappingScope: \"user\", rubyClass: \"User\", haxeModel: \"models.User\"})",
    "\tpublic static final scope:DeviseScope<User> = DeviseScope.of(ScopeName.named(\"user\"), RouteResource.named(\"users\"), User);",
    "}",
    "",
  ].join("\n"));
  writeFileSync(join(baseDir, "app", "auth", "PlainAuth.hx"), [
    "package app.auth;",
    "",
    "import devisehx.DeviseScope;",
    "import devisehx.RouteResource;",
    "import devisehx.ScopeName;",
    "import models.User;",
    "",
    "// This intentionally lacks @:deviseHxRoute metadata so the negative route",
    "// smoke proves arbitrary DeviseScope fields cannot authorize Haxe-owned routes.",
    "@:rubyNoEmit",
    "final class PlainAuth {",
    "\tpublic static final scope:DeviseScope<User> = DeviseScope.of(ScopeName.named(\"user\"), RouteResource.named(\"users\"), User);",
    "}",
    "",
  ].join("\n"));
  writeFileSync(join(baseDir, "app", "auth", "NonAuthorableAuth.hx"), [
    "package app.auth;",
    "",
    "import devisehx.DeviseScope;",
    "import devisehx.RouteResource;",
    "import devisehx.ScopeName;",
    "import models.User;",
    "",
    "// Adopted complex Devise routes still get typed auth helpers, but the",
    "// route metadata records why Haxe-owned route emission must stay disabled.",
    "@:rubyNoEmit",
    "final class NonAuthorableAuth {",
    "\t@:deviseHxRoute({schema: 1, routeAuthorable: false, resource: \"users\", mappingScope: \"user\", rubyClass: \"User\", haxeModel: \"models.User\", reason: \"existing devise_for uses unsupported options; keep this route Rails-owned\"})",
    "\tpublic static final scope:DeviseScope<User> = DeviseScope.of(ScopeName.named(\"user\"), RouteResource.named(\"users\"), User);",
    "}",
    "",
  ].join("\n"));
  writeFileSync(join(baseDir, "app", "auth", "AdminAuth.hx"), [
    "package app.auth;",
    "",
    "import devisehx.DeviseScope;",
    "import devisehx.RouteResource;",
    "import devisehx.ScopeName;",
    "import models.Admin;",
    "",
    "// Generated DeviseHx route metadata also supports typed split mappings.",
    "@:rubyNoEmit",
    "final class AdminAuth {",
    "\t@:deviseHxRoute({schema: 1, routeAuthorable: true, resource: \"admins\", mappingScope: \"admin\", rubyClass: \"Admin\", haxeModel: \"models.Admin\"})",
    "\tpublic static final scope:DeviseScope<Admin> = DeviseScope.of(ScopeName.named(\"admin\"), RouteResource.named(\"admins\"), Admin);",
    "}",
    "",
  ].join("\n"));
}

function expectInvalidRouteDslFailure(name, appRoutesLines, expectedError, extraFiles = {}) {
  rmSync(invalidSourceDir, { force: true, recursive: true });
  rmSync(invalidOutputDir, { force: true, recursive: true });
  mkdirSync(join(invalidSourceDir, "routes"), { recursive: true });
  writeCommonTypes(invalidSourceDir);
  for (const [relativePath, lines] of Object.entries(extraFiles)) {
    writeFileSync(join(invalidSourceDir, relativePath), lines.join("\n"));
  }
  writeFileSync(join(invalidSourceDir, "InvalidRouteDslMain.hx"), [
    "import routes.AppRoutes;",
    "",
    "class InvalidRouteDslMain {",
    "\tstatic function main() {",
    "\t\tvar routes:Class<AppRoutes> = null;",
    "\t\tSys.println(routes != null);",
    "\t}",
    "}",
    "",
  ].join("\n"));
  writeFileSync(join(invalidSourceDir, "routes", "AppRoutes.hx"), appRoutesLines.join("\n"));

  const result = compileWithFirstAvailableReflaxe(invalidSourceDir, invalidOutputDir, "InvalidRouteDslMain", true);
  if (result.status === 0) {
    console.error(`[routes-dsl] invalid route DSL case compiled successfully: ${name}`);
    process.exit(1);
  }
  const output = `${result.stdout}\n${result.stderr}`;
  if (!output.includes(expectedError)) {
    console.error(`[routes-dsl] invalid route DSL case "${name}" did not fail with expected diagnostic: ${expectedError}`);
    process.stdout.write(result.stdout);
    process.stderr.write(result.stderr);
    process.exit(1);
  }
}

function compileWithFirstAvailableReflaxe(source, output, main, allowFailure = false, extraDefines = [], cwd = root) {
  let sawCandidate = false;
  let lastResult = null;
  for (const reflaxeSrc of reflaxeCandidates) {
    if (!existsSync(join(reflaxeSrc, "reflaxe", "ReflectCompiler.hx"))) {
      continue;
    }
    sawCandidate = true;
    const args = [
      "-D",
      `ruby_output=${output}`,
      "-D",
      "reflaxe_runtime",
      "-D",
      "reflaxe_ruby_rails",
      ...extraDefines.flatMap((define) => ["-D", define]),
      "-cp",
      join(root, "src"),
      "-cp",
      source,
      "-cp",
      reflaxeSrc,
      "--macro",
      "reflaxe.ruby.CompilerBootstrap.Start()",
      "--macro",
      "reflaxe.ruby.CompilerInit.Start()",
      "-main",
      main,
    ];
    const result = run("haxe", args, { allowFailure, cwd });
    lastResult = result;
    if (allowFailure || result.status === 0) {
      return result;
    }
  }
  if (!sawCandidate) {
    console.error("[routes-dsl] Unable to run route DSL smoke; no Reflaxe candidate found.");
    process.exit(1);
  }
  return lastResult;
}

function run(command, args, options = {}) {
  const result = spawnSync(command, args, {
    cwd: options.cwd ?? root,
    encoding: "utf8",
    stdio: ["ignore", "pipe", "pipe"],
  });
  if (result.status !== 0 && !options.allowFailure) {
    process.stdout.write(result.stdout);
    process.stderr.write(result.stderr);
    process.exit(result.status ?? 1);
  }
  return result;
}
