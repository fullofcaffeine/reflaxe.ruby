#!/usr/bin/env node
"use strict";

// The typed cache in Rails: a hit, a miss, the end of `expires_in`, a changed
// record, the values that come out of `Marshal`, and the digest that Rails makes
// of a generated template and its partials.
//
// test/snapshots/m1/rails_cache shows the Ruby and ERB.

const { join } = require("node:path");
const { createApp, createLane, railsAvailable, root, runRailsTests } = require("./lib/small-rails-app");

const lane = createLane("rails-cache");
const app = lane.stage("compile and build the app", () => createApp(lane, {
  fixture: join(root, "test", "fixtures", "rails_cache"),
  name: "rails_cache",
  config: `    config.cache_store = :memory_store
    config.action_controller.perform_caching = true
    config.i18n.available_locales = [:en, :de]
`,
}));
if (railsAvailable(lane, app)) lane.stage("rails tests", () => runRailsTests(lane, app));
