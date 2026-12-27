# frozen_string_literal: true

# What plain Rails does with the mistakes that the docs show
# (`npm run test:plain-rails-claims`).
#
# README.md, docs/why-rubyhx.md and the example READMEs say that RailsHx finds a
# mistake at compile time and that Rails finds it only at run time, or never.
# `npm run test:docs-diagnostics` proves the first half. This file proves the
# second half for the claims that a small app in one process can show. No Haxe
# code runs here: each test is the plain Rails version of a mistake.
#
# When a test fails after a Rails update, change the claim in the docs too.

require "tmpdir"
require "logger"
require "rails"
require "active_record/railtie"
require "action_controller/railtie"
require "action_view/railtie"
require "active_job/railtie"
require "action_cable/engine"
require "action_cable/test_helper"
require "active_support/core_ext/string"
require "minitest/autorun"

VIEWS = Dir.mktmpdir("hxruby-plain-rails.")
Minitest.after_run { FileUtils.remove_entry(VIEWS) }

{
  "todos/_form.html.erb" => "<p>Signed in as <%= current_user_nam %>.</p>",
  "todos/_list.html.erb" => "<% todos.each do |todo| %><li><%= todo.title %></li><% end %>",
  "todos/_row.html.erb" => "<b><%= todo.user.nmae %></b>",
  "todos/_badge.html.erb" => "<b><%= user.name %></b>",
  "todos/_tags.html.erb" => "<p>text</div>"
}.each do |path, source|
  FileUtils.mkdir_p(File.dirname(File.join(VIEWS, path)))
  File.write(File.join(VIEWS, path), source)
end

class PlainApp < Rails::Application
  config.load_defaults Rails::VERSION::STRING.to_f
  config.root = VIEWS
  config.eager_load = false
  config.secret_key_base = "plain-rails-claims"
  config.logger = Logger.new(IO::NULL)
  config.active_job.queue_adapter = :test
  config.hosts.clear
  config.action_cable.cable = { "adapter" => "test" }
end

ENV["DATABASE_URL"] = "sqlite3::memory:"
PlainApp.initialize!
ActiveRecord::Base.establish_connection(adapter: "sqlite3", database: ":memory:")
ActiveRecord::Schema.verbose = false
ActiveRecord::Schema.define do
  create_table(:users) do |table|
    table.string :name
    table.string :role
  end
  create_table(:todos) do |table|
    table.string :title
    table.text :notes
    table.boolean :is_completed, null: false, default: false
    table.references :user
    table.decimal :cost, precision: 8, scale: 2
  end
end

class User < ActiveRecord::Base
  has_many :todos
  enum :role, { member: "member", admin: "admin" }
end

class Todo < ActiveRecord::Base
  belongs_to :user, optional: true
end

class MistakenTodo < ActiveRecord::Base
  self.table_name = "todos"
  belongs_to :user, optional: true, inverse_of: :todoz
end

class SendWelcomeEmailJob < ActiveJob::Base
  def perform(user_id, template) = [user_id, template]
end

class TodosController < ActionController::Base
  def index = render(plain: "ok", status: :not_fund)
end

class FilteredController < ActionController::Base
  before_action :load_todoo
  def index = render(plain: "ok")
end

PlainApp.routes.draw do
  resources :todos, only: [:index, :destroy]
  patch "todos/:id/complete", to: "todos#complete_all", as: :complete_todo
  get "filtered", to: "filtered#index"
  get "*page", to: "todos#index", as: :page
end

class PlainRailsClaimsTest < ActiveSupport::TestCase
  include Rails.application.routes.url_helpers
  include ActionCable::TestHelper

  setup do
    ActiveRecord::Base.connection.begin_transaction(joinable: false)
    @ada = User.create!(name: "Ada", role: "admin")
    @todo = Todo.create!(title: "ship", user: @ada)
  end

  teardown { ActiveRecord::Base.connection.rollback_transaction }

  # ---- Params --------------------------------------------------------------

  test "a permit list with a typo or a field of another model drops the value without an error" do
    params = ActionController::Parameters.new(todo: { title: "ship", notes: "today" })

    assert_equal({ "notes" => "today" }, params.require(:todo).permit(:titel, :notes).to_h)
    assert_equal({ "title" => "ship" }, params.require(:todo).permit(:title, :email).to_h)
    assert_nil(Todo.create!(params.require(:todo).permit(:titel, :notes)).title)
  end

  # ---- Queries -------------------------------------------------------------

  test "an unknown column fails when the query runs, not when it is built" do
    relation = Todo.where(is_completd: true)
    assert_raises(ActiveRecord::StatementInvalid) { relation.to_a }
    assert_raises(ActiveRecord::StatementInvalid) { Todo.order(name: :asc).to_a }
  end

  test "the JSON of a record has every column, drops a misspelled name, and has a decimal as text" do
    todo = Todo.create!(title: "Ship", notes: "private", cost: "10.10")

    assert_equal Todo.column_names, JSON.parse(todo.to_json).keys
    assert_equal "{}", todo.to_json(only: [:titel])
    assert_equal '{"cost":"10.1"}', todo.to_json(only: [:cost])
  end

  test "a value of the wrong type is cast without an error" do
    assert_equal(0, Todo.where(is_completed: "yes").count)
  end

  test "an enum value that does not exist matches nothing without an error" do
    refute(@ada.role == "owner")
    assert_empty(User.where(role: "owner").to_a)
  end

  test "a misspelled attribute of an associated record raises NoMethodError" do
    assert_raises(NoMethodError) { @todo.user.nmae }
  end

  test "a misspelled inverse_of raises when the association is first used" do
    todo = MistakenTodo.find(@todo.id)
    assert_raises(ActiveRecord::InverseOfAssociationNotFoundError) { todo.user }
  end

  test "a scope with a reserved name raises ArgumentError when the model loads" do
    assert_raises(ArgumentError) { Class.new(ActiveRecord::Base) { scope :allocate, -> { all } } }
  end

  # ---- Migrations ----------------------------------------------------------

  test "an index on a missing column and a column of a missing table fail in the migration" do
    connection = ActiveRecord::Base.connection
    assert_raises(ActiveRecord::StatementInvalid) { connection.add_index(:todos, :missing_title) }
    assert_raises(ActiveRecord::StatementInvalid) { connection.add_column(:userz, :email, :string) }
  end

  test "a time column drops a default that is not a time value" do
    connection = ActiveRecord::Base.connection
    connection.create_table(:stamps) { |table| table.datetime(:seen_at, default: "CURRENT_TIMESTAMP") }
    assert_nil(connection.columns(:stamps).find { |column| column.name == "seen_at" }.default)
  end

  # ---- Views ---------------------------------------------------------------

  test "a missing or misspelled local raises NameError when the template renders" do
    assert_view_error(NameError, "todos/form", { current_user_name: "Ada" })
    assert_view_error(NameError, "todos/list", { items: [@todo] })
  end

  test "a misspelled column in a view raises NoMethodError when the row renders" do
    assert_view_error(NoMethodError, "todos/row", { todo: @todo })
  end

  test "a Hash in place of an object raises NoMethodError when the view reads a field" do
    assert_view_error(NoMethodError, "todos/badge", { user: { "name" => "Ada" } })
  end

  test "a local that the partial does not read is ignored" do
    assert_equal("<li>ship</li>", render_partial("todos/list", { todos: [@todo], extra: 1 }))
  end

  test "a wrong closing tag renders as it is" do
    assert_equal("<p>text</div>", render_partial("todos/tags", {}))
  end

  test "a missing template raises MissingTemplate when the page renders" do
    assert_raises(ActionView::MissingTemplate) { render_partial("todos/missing", {}) }
  end

  test "a form field that the model does not have posts a wrong name without an error" do
    field = ->(**form) { view.form_with(url: "/todos", **form) { |builder| builder.text_field(:titel) } }

    assert_includes(field.call(scope: :todo), 'name="todo[titel]"')
    assert_includes(field.call(model: @todo), 'name="todo[titel]"')
  end

  # ---- Routes and controllers ----------------------------------------------

  test "a route to a missing action fails when the URL is requested" do
    assert_raises(AbstractController::ActionNotFound) { request("/todos/1", "DELETE") }
    assert_raises(AbstractController::ActionNotFound) { request("/todos/1/complete", "PATCH") }
  end

  test "a missing filter method raises NoMethodError on the first request" do
    assert_raises(NoMethodError) { request("/filtered") }
  end

  test "a misspelled status raises when the action renders" do
    error = assert_raises(ArgumentError) { request("/todos") }
    assert_includes(error.message, "not_fund")
  end

  test "a missing route helper and a missing id fail when the line runs" do
    assert_raises(NameError) { missing_path }
    assert_raises(ActionController::UrlGenerationError) { complete_todo_path }
  end

  test "a glob route keeps a slash at the start of its value" do
    assert_equal("//evil.example", page_path("/evil.example"))
  end

  # ---- Jobs, broadcasts, events, and Ruby ----------------------------------

  test "a job with wrong arguments is enqueued" do
    assert(SendWelcomeEmailJob.perform_later("42", "welcome"))
    assert(SendWelcomeEmailJob.perform_later("42"))
    assert_raises(ArgumentError) { SendWelcomeEmailJob.new.perform("42") }
  end

  test "a broadcast sends a payload of the wrong type" do
    assert_broadcast_on("todos", { title: "ship", completed: "no" }) do
      ActionCable.server.broadcast("todos", { title: "ship", completed: "no" })
    end
  end

  test "a notification gives the subscriber a payload of the wrong type" do
    seen = nil
    ActiveSupport::Notifications.subscribed(->(*event) { seen = event.last }, "todo.saved") do
      ActiveSupport::Notifications.instrument("todo.saved", id: "42")
    end
    assert_equal("42", seen[:id])
  end

  test "the price service of rails_interop_app formats a String without an error" do
    require_relative "../examples/rails_interop_app/rails/app/services/legacy_price_formatter"

    assert_equal("$0.13", LegacyPriceFormatter.call("12.99"))
  end

  test "an ActiveSupport method on another type raises NoMethodError" do
    assert_raises(NoMethodError) { 42.squish }
  end

  test "case/in without a branch raises NoMatchingPatternError" do
    assert_raises(NoMatchingPatternError) do
      case :refunded
      in :draft then "draft"
      in :paid then "paid"
      end
    end
  end

  private

  def view
    ActionView::Base.with_empty_template_cache.with_view_paths([VIEWS], {}, TodosController.new.tap { |it| it.request = ActionDispatch::TestRequest.create })
  end

  def render_partial(name, locals) = view.render(partial: name, locals: locals)

  def assert_view_error(expected, name, locals)
    error = assert_raises(ActionView::Template::Error) { render_partial(name, locals) }
    assert_instance_of(expected, error.cause)
  end

  # Calls the router, without the middleware that turns an error into a page.
  def request(path, method = "GET")
    Rails.application.routes.call(Rack::MockRequest.env_for(path, method: method))
  end
end
