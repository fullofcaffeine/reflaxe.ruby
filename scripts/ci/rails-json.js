#!/usr/bin/env node
"use strict";

// Typed JSON responses in Rails: the exact bytes, the number of queries, and the
// statuses. Typed request bodies: the values, and status 400 for each wrong one. A
// client in JavaScript, compiled from Haxe with the same typedefs, then reads the
// bodies that Rails sent. Another one sends the requests of a `JsonApi`.
//
// test/snapshots/m1/rails_json shows the Ruby.

const { join } = require("node:path");
const { createApp, createLane, railsAvailable, root, runRailsTests } = require("./lib/small-rails-app");

const lane = createLane("rails-json");
const fixture = join(root, "test", "fixtures", "rails_json");
const app = lane.stage("compile and build the app", () => createApp(lane, { fixture, name: "rails_json" }));
const client = join(app, "project_client.js");
lane.stage("compile the client", () => lane.run("haxe", ["-cp", join(root, "std"), "-cp", join(fixture, "src_haxe"), "-main", "client.ProjectClient", "-js", client]));
lane.stage("the client sends the requests", () => {
  const requests = join(app, "request_client.js");
  lane.run("haxe", ["-cp", join(root, "std"), "-cp", join(fixture, "src_haxe"), "-main", "client.RequestClient", "-js", requests]);
  const sent = lane.run("node", ["--require", join(fixture, "client", "window.js"), requests]).stdout;
  const token = "x-csrf-token: the token";
  const expected = [
    "GET /projects.json?search=a%26b%20c [accept: application/json]",
    "7",
    `POST /orders [accept: application/json, content-type: application/json, ${token}] {"customer":"Ada","stage":"open","lines":[{"sku":"K1","count":2}],"express":false}`,
    "2",
    `POST /orders/many [accept: application/json, content-type: application/json, ${token}] [{"sku":"K1","count":1},{"sku":"K2","count":1}]`,
    "K1,K2",
    `POST /orders/rename [accept: application/json, content-type: application/json, ${token}] "Ada"`,
    "Ada",
    `DELETE /projects/a%2Fb [accept: application/json, ${token}]`,
    `DELETE /projects/5 [accept: application/json, ${token}]`,
    "GET /projects/4 [accept: application/json]",
    "failed with 404",
    "",
  ].join("\n");
  if (sent !== expected) lane.fail(`the client sent\n${sent}\nand not\n${expected}`);
});
if (railsAvailable(lane, app)) {
  lane.stage("rails tests", () => runRailsTests(lane, app));
  lane.stage("the client reads the responses", () => {
    const bodies = ["page", "errors", "browse"].map((name) => join(app, "tmp", name + ".json"));
    const read = lane.run("node", [client, ...bodies]).stdout;
    const expected = [
      "Boat, a draft, 4, no date, never, on time, , , nobody",
      "Kite, is open, 11.1, 2025-01-02, 1735787045678, late, cut=true, Ada:Sew:2.5+Bob:Fly:1, Paris",
      "2 in all, 1 open",
      "Page 1, 2 per page, next true, Kite",
      "Title can't be blank",
      "",
    ].join("\n");
    if (read !== expected) lane.fail(`the client read\n${read}\nand not\n${expected}`);
  });
}
