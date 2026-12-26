#!/usr/bin/env node
"use strict";

// `redirect`, `shallow` and `concern` of RoutesDsl in Rails: the answers, the
// helper names, and the check of the route manifest against `rails routes`.
//
// The controllers read `params().route(...)`, so the compile also proves that
// the compiler and Rails give each route the same segments.

const { writeFileSync } = require("node:fs");
const { join } = require("node:path");
const { createApp, createLane, railsAvailable, railsEnv, root, runRailsTests } = require("./lib/small-rails-app");

const lane = createLane("rails-route-forms");
const fixture = join(root, "test", "fixtures", "rails_route_forms");
const app = lane.stage("compile and build the app", () => createApp(lane, { fixture, name: "rails_route_forms" }));
if (railsAvailable(lane, app)) {
  lane.stage("rails tests", () => runRailsTests(lane, app));
  lane.stage("the manifest has the routes of Rails", () => {
    const listed = join(app, "tmp", "routes.txt");
    writeFileSync(listed, lane.run("bundle", ["exec", "rails", "routes"], { cwd: app, env: railsEnv }).stdout);
    const manifest = join(root, "test", ".generated", "rails_route_forms", ".railshx", "routes.haxe.json");
    lane.run("ruby", [
      ...["-I", join(root, "lib"), "-r", "hxruby/generators/routes_parity"],
      ...["-e", "HXRuby::Generators::RoutesParity.run(ARGV)", "--", "--manifest", manifest, "--input", listed],
    ]);
  });
}
