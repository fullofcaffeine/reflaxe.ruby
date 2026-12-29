// The files of a small Rails app with a database: what `rails new` gives an
// app before RailsHx adds anything.
//   rspec     the Gemfile has rspec-rails, in the group that the install
//             instructions of rspec-rails name.
//   minitest  the app has test/test_helper.rb. An RSpec app has none by default.
//   factoryBot  only the typed factory tests need the optional gem.
//   railties  more files of Rails to load, such as "active_job/railtie".
//   settings  more lines for the application class.

const { copyFileSync, mkdirSync, readdirSync, writeFileSync } = require("node:fs");
const { dirname, join } = require("node:path");

function writeRailsHostFiles(baseDir, { rspec = false, minitest = !rspec, factoryBot = false, railties = [], settings = [] } = {}) {
  writeRuntimeFile(baseDir, "Gemfile", `source "https://rubygems.org"

gem "rails", ">= 7.0"
gem "sqlite3", "~> 2.10", ">= 2.10.2"
${factoryBot ? 'gem "factory_bot", "6.7.0", group: :test\n' : ""}${rspec ? `
group :development, :test do
  gem "rspec-rails", ">= 8.0"
end
` : ""}`);

  writeRuntimeFile(baseDir, "config/boot.rb", `ENV["BUNDLE_GEMFILE"] ||= File.expand_path("../Gemfile", __dir__)

require "bundler/setup"
`);

  writeRuntimeFile(baseDir, "Rakefile", `require_relative "config/application"

Rails.application.load_tasks
`);

  writeRuntimeFile(baseDir, "config/application.rb", `require "rails"
require "active_record/railtie"
require "action_controller/railtie"
require "action_view/railtie"
${railties.map((railtie) => `require "${railtie}"\n`).join("")}
module HXRubyScaffoldRuntime
  class Application < Rails::Application
    config.load_defaults 7.0
    config.eager_load = false
    config.root = File.expand_path("..", __dir__)
    config.action_controller.allow_forgery_protection = false
${settings.map((setting) => `    ${setting}\n`).join("")}  end
end
`);

  writeRuntimeFile(baseDir, "config/environment.rb", `require_relative "application"

Rails.application.initialize!
`);

  writeRuntimeFile(baseDir, "bin/rails", `#!/usr/bin/env ruby
APP_PATH = File.expand_path("../config/application", __dir__)
require_relative "../config/boot"
require "rails/commands"
`);

  writeRuntimeFile(baseDir, "config/database.yml", `test:
  adapter: sqlite3
  database: db/test.sqlite3
`);

  writeRuntimeFile(baseDir, "app/models/application_record.rb", `class ApplicationRecord < ActiveRecord::Base
  self.abstract_class = true
end
`);

  writeRuntimeFile(baseDir, "app/controllers/application_controller.rb", `class ApplicationController < ActionController::Base
end
`);

  if (!minitest) {
    return;
  }
  writeRuntimeFile(baseDir, "test/test_helper.rb", `ENV["RAILS_ENV"] ||= "test"
require_relative "../config/environment"
require "rails/test_help"

ActiveRecord::Migration.maintain_test_schema!
`);
}

function copyTree(source, target) {
  mkdirSync(target, { recursive: true });
  for (const entry of readdirSync(source, { withFileTypes: true })) {
    const sourcePath = join(source, entry.name);
    const targetPath = join(target, entry.name);
    if (entry.isDirectory()) {
      copyTree(sourcePath, targetPath);
    } else if (entry.isFile()) {
      mkdirSync(dirname(targetPath), { recursive: true });
      copyFileSync(sourcePath, targetPath);
    }
  }
}

function writeRuntimeFile(baseDir, relativePath, content) {
  const fullPath = join(baseDir, relativePath);
  mkdirSync(dirname(fullPath), { recursive: true });
  writeFileSync(fullPath, content);
}

module.exports = { copyTree, writeRailsHostFiles, writeRuntimeFile };
