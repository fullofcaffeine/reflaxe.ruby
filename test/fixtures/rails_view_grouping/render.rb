# frozen_string_literal: true

# Renders the rails_view_grouping output in a real Rails application.
#
#   ruby render.rb <output-dir>
#
# <output-dir>/oracle.json holds the values of the same expressions from the
# Haxe interpreter. `scripts/ci/component-smoke.js` writes it and runs this file.

require "json"
require "logger"
require "rails"
require "action_controller/railtie"

OUTPUT = File.expand_path(ARGV.fetch(0))

class ViewGroupingApp < Rails::Application
  config.root = OUTPUT
  config.eager_load = false
  config.logger = Logger.new(nil)
  config.secret_key_base = "view-grouping"
  initializer("railshx.ignore_runtime", before: :set_autoload_paths) do
    Rails.autoloaders.main.ignore("#{OUTPUT}/app/lib/railshx/runtime")
  end
end

class ApplicationController < ActionController::Base; end

Rails.application.initialize!

def check(label, actual, expected)
  return if actual == expected

  abort "[components] view grouping, #{label}: expected #{expected.inspect}, got #{actual.inspect}"
end

def render(partial, locals, flash = {})
  hash = ActionDispatch::Flash::FlashHash.new(flash)
  ApplicationController.renderer.new("action_dispatch.request.flash_hash" => hash).render(partial: "grouping/#{partial}", locals: locals)
end

def visible(html)
  html.scan(/<i id="([\w-]+)">/).flatten
end

rows = JSON.parse(File.read(File.join(OUTPUT, "oracle.json")))
check("row count", rows.length, 8)
rows.each do |row|
  locals = row.fetch("locals").transform_keys(&:to_sym)
  who = locals.slice(:admin, :owner, :locked, :used, :limit)

  # Content that a guard hides from this user must not be in the page.
  allowed = row.fetch("guards").select { |_, shown| shown }.keys
  check("guards for #{who}", visible(render("guards", locals)).sort, (allowed + ["no-flash"]).sort)

  html = render("values", locals)
  check("attribute for #{who}", html[/<section title="([^"]*)">/, 1], row.fetch("attribute"))
  row.fetch("values").each do |id, text|
    check("#{id} for #{who}", html[%r{<i id="#{id}">(.*?)</i>}m, 1], text)
  end
  check("loop for #{who}", html.scan(%r{<li>(.*?)</li>}).flatten, row.fetch("items"))
  link = row.fetch("link")
  check("helper argument for #{who}", html[%r{<a [^>]*</a>|<a .*?</a>}m], %(<a title="#{link['title']}" href="/items">#{link['text']}</a>))
  check("helper option for #{who}", html.include?(locals[:title].truncate(row.fetch("length"))), true)
  check("partial locals for #{who}", html[%r{<em>(.*?)</em>}, 1], row.fetch("notice"))

  check("plain for #{who}", render("plain", locals).scan(%r{<p>(.*?)</p>}).flatten, row.fetch("plain"))
end

# `!hasMessage()` is a negated `||` that the compiler writes itself.
locals = rows.first.fetch("locals").transform_keys(&:to_sym)
[{ "alert" => "a" }, { "notice" => "n" }, { "alert" => "a", "notice" => "n" }].each do |flash|
  check("no-flash guard with #{flash}", visible(render("guards", locals, flash)).include?("no-flash"), false)
end

puts "[components] view grouping OK (Rails #{Rails.version})"
