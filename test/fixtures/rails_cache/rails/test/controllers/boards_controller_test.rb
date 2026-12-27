require "test_helper"
require_relative "../schema"

class BoardsControllerTest < ActionDispatch::IntegrationTest
  setup do
    Rails.cache.clear
    @board = Board.create!(title: "Work")
    @card = @board.cards.create!(name: "Write")
  end

  teardown { Board.delete_all && Card.delete_all }

  test "a part of the page comes from the cache until its record changes" do
    get "/boards"
    assert_select "li", text: "Write"

    # No callback runs, so `updated_at` and the key stay the same.
    @card.update_column(:name, "Unseen")
    get "/boards"
    assert_select "li", text: "Write"

    @card.update!(name: "Read")
    get "/boards"
    assert_select "li", text: "Read"
  end

  test "a part with a time is new after that time" do
    get "/boards"
    Board.create!(title: "Home")
    get "/boards"
    assert_select "p", text: "1 boards"

    travel 11.minutes do
      get "/boards"
      assert_select "p", text: "2 boards"
    end
  end

  test "each locale has its own part" do
    get "/boards"
    Board.create!(title: "Home")
    I18n.with_locale(:de) { get "/boards" }

    assert_select "p", text: "2 boards"
  end

  test "Rails finds the partial in the generated template" do
    tree = ActionView::Digestor.tree("boards/index", lookup(Rails.root.join("app/views")))

    assert_equal ["boards/card"], tree.children.map(&:logical_name)
  end

  test "a changed partial changes the key of the page that renders it" do
    Dir.mktmpdir do |directory|
      FileUtils.cp_r(Rails.root.join("app/views/boards"), directory)
      before = digest(directory)
      assert_equal before, digest(directory)

      card = File.join(directory, "boards/_card.html.erb")
      File.write(card, File.read(card).sub("<li>", "<li class=\"card\">"))
      assert_not_equal before, digest(directory)
    end
  end

  private

  def digest(views)
    ActionView::LookupContext::DetailsKey.clear
    ActionView::Digestor.digest(name: "boards/index", format: :html, finder: lookup(views))
  end

  def lookup(views)
    ActionView::LookupContext.new([views.to_s])
  end
end
