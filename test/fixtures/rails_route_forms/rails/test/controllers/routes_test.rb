require "test_helper"

class RoutesTest < ActionDispatch::IntegrationTest
  test "a redirect puts the segment into the destination" do
    get "/stories/7"
    assert_response :moved_permanently
    assert_redirected_to "/books/7"

    get start_path
    assert_response :found
    assert_redirected_to "/books?from=start"

    get "/help/a/b"
    assert_redirected_to "https://example.com/help/a/b"
  end

  # Rails decodes a segment, so this one holds `/evil.example`.
  test "a segment cannot choose the site" do
    get "/stories/%2Fevil.example"

    assert_equal "www.example.com", URI(response.location).host
  end

  test "a shallow route with an id leaves out the parent" do
    {
      book_pages_path(3) => ["/books/3/pages", "pages of 3"],
      page_path(5) => ["/pages/5", "page 5"],
      admin_shelf_path(4) => ["/admin/shelves/4", "shelf 4"],
      edit_admin_shelf_path(4) => ["/admin/shelves/4/edit", "edit shelf 4"]
    }.each do |path, (expected, body)|
      assert_equal expected, path
      get path
      assert_equal body, response.body
    end

    get "/books/3/pages/5"
    assert_response :not_found
  end

  test "a concern repeats its routes in each resource" do
    {
      book_comments_path(3) => "comments of book 3",
      page_comments_path(5) => "comments of page 5",
      history_book_path(3) => "history of 3",
      history_page_path(5) => "history of 5",
      recent_books_path => "recent",
      recent_book_pages_path(3) => "recent"
    }.each do |path, body|
      get path
      assert_equal body, response.body, path
    end
  end
end
