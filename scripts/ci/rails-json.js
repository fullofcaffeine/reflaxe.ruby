#!/usr/bin/env node
"use strict";

// Typed JSON responses in Rails: the exact bytes, the number of queries, and the
// statuses. Typed request bodies: the values, and status 400 for each wrong one. A client in JavaScript, compiled from Haxe with the same typedefs,
// then reads the bodies that Rails sent.
//
// test/snapshots/m1/rails_json shows the Ruby.

const { join } = require("node:path");
const { createApp, createLane, railsAvailable, root, runRailsTests } = require("./lib/small-rails-app");

const lane = createLane("rails-json");
const fixture = join(root, "test", "fixtures", "rails_json");
const app = lane.stage("compile and build the app", () => createApp(lane, { fixture, name: "rails_json" }));
const client = join(app, "project_client.js");
lane.stage("compile the client", () => lane.run("haxe", ["-cp", join(fixture, "src_haxe"), "-main", "client.ProjectClient", "-js", client]));
if (railsAvailable(lane, app)) {
  lane.stage("rails tests", () => runRailsTests(lane, app));
  lane.stage("the client reads the responses", () => {
    const read = lane.run("node", [client, join(app, "tmp", "page.json"), join(app, "tmp", "errors.json")]).stdout;
    const expected = [
      "Boat, a draft, 4, no date, never, on time, , , nobody",
      "Kite, is open, 11.1, 2025-01-02, 1735787045678, late, cut=true, Ada:Sew:2.5+Bob:Fly:1, Paris",
      "2 in all, 1 open",
      "Title can't be blank",
      "",
    ].join("\n");
    if (read !== expected) lane.fail(`the client read\n${read}\nand not\n${expected}`);
  });
}
