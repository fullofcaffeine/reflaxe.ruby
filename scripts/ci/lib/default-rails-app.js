const { mkdirSync, writeFileSync } = require("node:fs");
const { dirname, join } = require("node:path");

// The files of a default Rails 8.1 app that the install must leave alone. The
// content follows `rails new` (the railties 8.1 app templates and the
// importmap, turbo, and stimulus installers). config/application.rb loads only
// the railties that the boot check needs, so the fixture needs no database.
function writeDefaultRailsApp(appRoot) {
  const files = {
    "Rakefile": 'require_relative "config/application"\n\nRails.application.load_tasks\n',
    "AGENTS.md": "# Team agent rules\n\n- Run bin/rails test before you commit.\n",
    "config/boot.rb": 'ENV["BUNDLE_GEMFILE"] ||= File.expand_path("../Gemfile", __dir__)\n\nrequire "bundler/setup" # Set up gems listed in the Gemfile.\n',
    "config/environment.rb": 'require_relative "application"\n\nRails.application.initialize!\n',
    "config/application.rb": [
      'require_relative "boot"',
      "",
      'require "rails"',
      'require "action_controller/railtie"',
      'require "action_view/railtie"',
      "",
      "Bundler.require(*Rails.groups)",
      "",
      "module ExistingApp",
      "  class Application < Rails::Application",
      "    config.load_defaults 8.1",
      "",
      "    config.autoload_lib(ignore: %w[assets tasks])",
      "    config.eager_load = false",
      "  end",
      "end",
      "",
    ].join("\n"),
    "config/routes.rb": 'Rails.application.routes.draw do\n  get "up" => "rails/health#show", as: :rails_health_check\n  resources :posts\nend\n',
    "config/importmap.rb": [
      "# Pin npm packages by running ./bin/importmap",
      "",
      'pin "application"',
      'pin "@hotwired/turbo-rails", to: "turbo.min.js"',
      'pin "@hotwired/stimulus", to: "stimulus.min.js"',
      'pin "@hotwired/stimulus-loading", to: "stimulus-loading.js"',
      'pin_all_from "app/javascript/controllers", under: "controllers"',
      "",
    ].join("\n"),
    "app/javascript/application.js": '// Configure your import map in config/importmap.rb. Read more: https://github.com/rails/importmap-rails\nimport "@hotwired/turbo-rails"\nimport "controllers"\n',
    "app/assets/stylesheets/application.css": "/*\n * This is a manifest file that'll be compiled into application.css.\n */\n\n.posts { color: #123456; }\n",
    "app/controllers/application_controller.rb": "class ApplicationController < ActionController::Base\nend\n",
    "app/views/layouts/application.html.erb": [
      "<!DOCTYPE html>",
      "<html>",
      "  <head>",
      '    <title><%= content_for(:title) || "Existing App" %></title>',
      "    <%= csrf_meta_tags %>",
      "    <%= csp_meta_tag %>",
      '    <%= stylesheet_link_tag :app, "data-turbo-track": "reload" %>',
      "    <%= javascript_importmap_tags %>",
      "  </head>",
      "",
      "  <body>",
      "    <%= yield %>",
      "  </body>",
      "</html>",
      "",
    ].join("\n"),
  };
  for (const [relativePath, content] of Object.entries(files)) {
    const path = join(appRoot, relativePath);
    mkdirSync(dirname(path), { recursive: true });
    writeFileSync(path, content);
  }
  return files;
}

module.exports = { writeDefaultRailsApp };
