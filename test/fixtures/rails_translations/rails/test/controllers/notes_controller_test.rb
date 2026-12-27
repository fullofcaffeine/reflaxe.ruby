require "test_helper"

class NotesControllerTest < ActionDispatch::IntegrationTest
  test "the page in the default language" do
    get "/notes"

    assert_select "section[lang=en] h1[title=Notes]", text: "Hello <script>alert(1)</script>"
    assert_select "#count", text: "3 notes"
    assert_select "#total", text: "Total: 4.50, 100% of them"
    assert_select "#due", text: "Due 1 March"
    assert_select "#status", text: "Open"
    assert_select "li", text: "Mon"
    assert_select "a", text: "+ New note"
    assert_equal "Notes", flash[:notice]
  end

  test "the page in the second language" do
    get "/notes", params: { locale: "de", count: "1", status: "done" }

    assert_select "section[lang=de] h1[title=Notizen]"
    assert_select "#count", text: "Eine Notiz"
    assert_select "#due", text: "Fällig am 1. März"
    assert_select "#status", text: "Erledigt"
    assert_select "em", text: "Erledigt"
    assert_select "li", text: "Di"
  end

  test "Rails escapes the values of plain and of HTML texts" do
    get "/notes"

    assert_no_match(/<script>/, response.body)
    assert_includes response.body, "Hello &lt;script&gt;alert(1)&lt;/script&gt;"
    assert_includes response.body, '<p id="intro"><b>Welcome</b> &lt;script&gt;alert(1)&lt;/script&gt;</p>'
    assert_includes response.body, '<p id="count-html"><i>3</i> by &lt;script&gt;alert(1)&lt;/script&gt;</p>'
  end

  test "a text that one language lacks is marked and does not stop the page" do
    get "/notes", params: { locale: "de" }

    assert_response :success
    assert_select "#english span.translation_missing"
  end

  test "a status that is no key gives the fallback" do
    get "/notes", params: { status: "<b>" }

    assert_select "#status", text: "?"
  end

  test "a locale that the app does not have gives the default one" do
    get "/notes", params: { locale: "xx" }

    assert_select "section[lang=en]"
  end

  test "a controller in a namespace" do
    get "/admin/notes"

    assert_response :forbidden
    assert_includes response.body, "Only Ada &amp; Co can do this"
  end

  test "a class outside the controllers" do
    get "/report"

    assert_equal ["Notebook", "2 notes", "<b>Welcome</b> &lt;script&gt;", "Mar 01", "Neue Notiz (de)", "New note"], response.body.lines(chomp: true)
  end
end
