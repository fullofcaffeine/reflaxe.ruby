require "test_helper"
require_relative "../schema"

class ProjectsControllerTest < ActionDispatch::IntegrationTest
  SECRET = "a-private-digest"

  setup do
    @ada = Person.create!(name: "Ada", password_digest: SECRET)
    Profile.create!(city: "Paris", person_id: @ada.id)
    bob = Person.create!(name: "Bob", password_digest: SECRET)
    @kite = Project.create!(
      title: "Kite", stage: "open", budget: "10.10", due_on: Date.new(2025, 1, 2), lead: @ada,
      opened_at: Time.utc(2025, 1, 2, 3, 4, 5.678r), steps: [{stepName: "cut", isDone: true}]
    )
    @kite.tasks.create!(name: "Sew", owner: @ada, estimate: "1.50")
    @kite.tasks.create!(name: "Fly", owner: bob)
    @boat = Project.create!(title: "Boat", stage: "draft", budget: 3)
  end

  teardown { [Task, Project, Profile, Person].each(&:delete_all) }

  test "a record has the names, the order and the values of the typedef" do
    get "/projects/#{@kite.id}"

    assert_response :ok
    assert_equal "application/json", response.media_type
    assert_equal <<~JSON.delete("\n"), response.body
      {"id":#{@kite.id},"title":"Kite","stage":"open","budget":10.1,"dueOn":"2025-01-02",
      "openedAt":"2025-01-02T03:04:05.678Z","isLate":true,"steps":[{"stepName":"cut","isDone":true}],
      "tasks":[{"name":"Sew","estimate":1.5,"owner":{"name":"Ada"}},{"name":"Fly","estimate":null,"owner":{"name":"Bob"}}],
      "lead":{"name":"Ada","profile":{"city":"Paris"}}}
    JSON
  end

  test "null for each missing value" do
    get "/projects/#{@boat.id}"

    assert_equal [3.0, nil, nil, [], [], nil], response.parsed_body.values_at("budget", "dueOn", "openedAt", "steps", "tasks", "lead")
  end

  test "dates and times are the texts that Rails gives them" do
    get "/projects/#{@kite.id}"
    encoded = JSON.parse(@kite.reload.to_json)

    assert_equal encoded.values_at("due_on", "opened_at"), response.parsed_body.values_at("dueOn", "openedAt")
  end

  test "a page has the records and other values" do
    get "/projects"

    assert_equal %w[Boat Kite], response.parsed_body["projects"].map { |row| row["title"] }
    assert_equal [2, {"open" => 1}], response.parsed_body.values_at("total", "counts")
    assert_not_includes response.body, SECRET
    save_body "page"
  end

  test "an ordered page loads one extra row, keeps associations and needs no count" do
    third = Project.create!(title: "Kite", stage: "draft", budget: 2, lead: @ada)
    Project.create!(title: "Sail", stage: "draft", budget: 1)
    sql = []
    capture = ->(event) { sql << event.payload[:sql] if event.payload[:name] == "Project Load" }
    ActiveSupport::Notifications.subscribed(capture, "sql.active_record") do
      assert_equal 5, queries { get "/browse" }
    end
    assert_equal 1, sql.length
    assert_match(/LIMIT/i, sql.first)
    assert_response :ok
    page = response.parsed_body
    assert_equal [1, 2, true], page.values_at("page", "perPage", "hasNext")
    assert_equal [@boat.id, @kite.id], page.fetch("items").pluck("id")
    assert_equal "Ada", page.dig("items", 1, "tasks", 0, "owner", "name")
    assert_not_includes response.body, SECRET
    save_body "browse"

    get "/browse", params: {page: 2}
    page = response.parsed_body
    assert_equal [2, 2, false], page.values_at("page", "perPage", "hasNext")
    assert_equal third.id, page.dig("items", 0, "id")
    assert_equal %w[Kite Sail], page.fetch("items").pluck("title")

    get "/browse", params: {page: 3}
    assert_equal({"page" => 3, "perPage" => 2, "hasNext" => false, "items" => []}, response.parsed_body)
  end

  test "invalid pages cannot reach the database" do
    ["", "0", "-1", "1.5", "2x", " 2", ["1"], {x: "2"}, "1073741825", "9" * 100].each do |page|
      assert_equal 0, queries { get "/browse", params: {page: page} }, page.inspect
      assert_response :bad_request, page.inspect
    end
  end

  test "more records need no more queries" do
    few = queries { get "/projects" }
    3.times do |number|
      person = Person.create!(name: "P#{number}", password_digest: SECRET)
      Profile.create!(city: "Rome", person_id: person.id)
      project = Project.create!(title: "T#{number}", stage: "open", budget: 1, lead: person)
      2.times { project.tasks.create!(name: "x", owner: person) }
    end

    assert_equal few, queries { get "/projects" }
    # projects, tasks, owners, leads, profiles
    assert_equal 5, few

    one = queries { get "/projects/#{@kite.id}" }
    3.times { |number| @kite.tasks.create!(name: "y", owner: Person.create!(name: "Q#{number}", password_digest: SECRET)) }
    assert_equal one, queries { get "/projects/#{@kite.id}" }
  end

  test "names of the columns" do
    get "/rows"
    assert_equal '[{"title":"Boat","due_on":null},{"title":"Kite","due_on":"2025-01-02"}]', response.body

    assert_equal 1, queries { get "/latest" }
    assert_equal '{"title":"Boat","due_on":null}', response.body
  end

  test "statuses" do
    post "/projects", params: {project: {title: "Raft", stage: "draft", budget: "2"}}
    assert_response :created
    assert_equal({"id" => Project.last.id}, response.parsed_body)

    post "/projects", params: {project: {title: "", stage: "draft", budget: "2"}}
    assert_response :unprocessable_entity
    assert_equal '{"errors":["Title can\'t be blank"]}', response.body
    save_body "errors"

    get "/projects/0"
    assert_response :not_found
    assert_empty response.body
  end

  private

  # `scripts/ci/rails-json.js` gives these files to the client.
  def save_body(name)
    Rails.root.join("tmp").mkpath
    Rails.root.join("tmp/#{name}.json").write(response.body)
  end

  def queries(&block)
    count = 0
    counter = ->(event) { count += 1 unless %w[SCHEMA TRANSACTION].include?(event.payload[:name]) }
    ActiveSupport::Notifications.subscribed(counter, "sql.active_record", &block)
    count
  end
end
