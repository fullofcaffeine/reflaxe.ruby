# frozen_string_literal: true

require "digest"
require "fileutils"
require "json"
require "minitest/autorun"
require "tmpdir"
require "hxruby/error_positions"
require "hxruby/trace"

# HXRuby::SourceMap, HXRuby::Trace and HXRuby::ErrorPositions without a compiler.
# scripts/ci/source-map.js runs the same classes with maps that the compiler wrote.
class SourceMapTest < Minitest::Test
  RUBY = "class Todo\n  def trim\n    raise\n  end\nend\n"

  def setup
    @root = File.realpath(Dir.mktmpdir("hxruby-source-map"))
    write("app/models/todo.rb", RUBY)
    write("app/views/todos/index.html.erb", "<p>\n<%= title %>\n</p>\n")
    write_map
    @map = HXRuby::SourceMap.new(path("tmp/hxruby/source_map.json"))
  end

  def teardown
    FileUtils.rm_rf(@root)
  end

  def test_a_line_has_the_place_in_haxe
    assert_equal "src/models/Todo.hx:17", @map.position("app/models/todo.rb", 3).to_s
    assert_equal "src/models/Todo.hx:17", @map.position(path("app/models/todo.rb"), 3).to_s
    assert_equal "src/shared/Rules.hx:4", @map.position("./app/models/todo.rb", 4).to_s
    assert_equal "src/views/TodoIndex.hx:9", @map.position("app/views/todos/index.html.erb", 2).to_s
  end

  def test_a_path_through_a_link_is_the_same_file
    link = "#{@root}-link"
    File.symlink(@root, link)
    assert_equal "src/models/Todo.hx:17", @map.position(File.join(link, "app/models/todo.rb"), 3).to_s
  ensure
    FileUtils.rm_f(link)
  end

  def test_no_answer_has_a_reason
    assert_equal [nil, "no_position"], @map.answer("app/models/todo.rb", 1).to_a
    assert_equal [nil, "no_position"], @map.answer("app/models/todo.rb", 99).to_a
    assert_equal [nil, "unknown_file"], @map.answer("app/models/user.rb", 3).to_a
    assert_equal [nil, "unknown_file"], @map.answer("/nowhere/app/models/todo.rb", 3).to_a
  end

  def test_an_edited_file_has_no_positions_until_the_next_compile
    refute_nil @map.position("app/models/todo.rb", 3)
    write("app/models/todo.rb", "# a note\n#{RUBY}")
    assert_equal [nil, "file_changed"], @map.answer("app/models/todo.rb", 3).to_a
    refute_nil @map.position("app/views/todos/index.html.erb", 2)

    write_map(line: 18)
    assert_equal "src/models/Todo.hx:18", @map.position("app/models/todo.rb", 3).to_s
    FileUtils.rm_f(path("app/models/todo.rb"))
    assert_equal [nil, "file_missing"], @map.answer("app/models/todo.rb", 3).to_a
  end

  def test_a_map_that_cannot_be_read_changes_nothing
    frame = "app/models/todo.rb:3:in 'Todo#trim'"
    good = File.read(path("tmp/hxruby/source_map.json"))
    broken_file = JSON.parse(good)
    broken_file["files"]["app/models/todo.rb"].delete("lines")
    contents = ["", "{", "[]", "null", "{\"version\":1}", good.sub('"version":1', '"version":2'), good.sub("../..", "../../nowhere"), JSON.generate(broken_file),
                good.b.sub("Todo.hx", "\xFF.hx".b)]
    contents.each do |content|
      File.binwrite(path("tmp/hxruby/source_map.json"), content)
      map = HXRuby::SourceMap.new(path("tmp/hxruby/source_map.json"))
      assert_equal frame, map.annotate(frame), content
      assert_nil map.position("app/models/todo.rb", 3), content
      assert_empty map.positions([frame]), content
    end
    FileUtils.rm_rf(path("tmp"))
    assert_equal frame, @map.annotate(frame)
    assert_equal frame, @map.replace(frame) { flunk }
    assert_nil @map.root
  end

  def test_a_frame_keeps_the_ruby_line_first
    assert_equal "app/models/todo.rb:3 (src/models/Todo.hx:17):in 'Todo#trim'", @map.annotate("app/models/todo.rb:3:in 'Todo#trim'")
    assert_equal "app/models/todo.rb:3 (src/models/Todo.hx:17):in `trim'", @map.annotate("app/models/todo.rb:3:in `trim'")
    assert_equal "app/models/todo.rb:3 (src/models/Todo.hx:17)", @map.annotate("app/models/todo.rb:3")
    twice = @map.annotate(@map.annotate("app/models/todo.rb:3:in 'Todo#trim'"))
    assert_equal "app/models/todo.rb:3 (src/models/Todo.hx:17):in 'Todo#trim'", twice
    ["devise (4.9.4) app/models/todo.rb:3:in 'x'", "app/models/user.rb:3", "app/models/todo.rb", "", "(eval at x.rb:3):1"].each do |frame|
      assert_same frame, @map.annotate(frame)
    end
  end

  def test_a_trace_in_any_text
    trace = HXRuby::Trace.new(@map)
    {
      "app/models/todo.rb:3:in 'Todo#trim'" => "app/models/todo.rb:3 (src/models/Todo.hx:17):in 'Todo#trim'",
      "Failure:\nTodoTest#test_a [app/models/todo.rb:3]:\n" => "Failure:\nTodoTest#test_a [app/models/todo.rb:3 (src/models/Todo.hx:17)]:\n",
      "\e[31mapp/models/todo.rb:3\e[0m" => "\e[31mapp/models/todo.rb:3 (src/models/Todo.hx:17)\e[0m",
      "\tfrom /srv/my app/app/models/todo.rb:3:in" => "\tfrom /srv/my app/app/models/todo.rb:3 (src/models/Todo.hx:17):in",
      "#{@root}/app/models/todo.rb:3" => "#{@root}/app/models/todo.rb:3 (src/models/Todo.hx:17)"
    }.each { |text, expected| assert_equal expected, trace.text(text) }
    [
      "app/models/todo.rb:3 (src/models/Todo.hx:17):in 'Todo#trim'",
      "devise (4.9.4) app/models/todo.rb:3:in 'x'",
      "/usr/lib/ruby/gems/3.4.0/gems/devise-4.9.4/app/models/todo.rb:3",
      "app/models/todo.rb:1",
      "other_app/models/todo.rb:3",
      "No trace here: 12:30"
    ].each { |text| assert_equal text, trace.text(text) }
  end

  def test_a_trace_as_json
    document = JSON.parse(HXRuby::Trace.new(@map).json("app/models/todo.rb:3:in 'a'\n/x/gems/a/b.rb:1:in 'b'\napp/models/todo.rb:1:in 'c'\n"))
    assert_equal [1, "hxruby", "hxruby:trace", true], document.values_at("schemaVersion", "tool", "task", "ok")
    assert_equal [
      { "ruby" => { "file" => "app/models/todo.rb", "line" => 3 }, "haxe" => { "file" => "src/models/Todo.hx", "line" => 17 }, "reason" => nil },
      { "ruby" => { "file" => "app/models/todo.rb", "line" => 1 }, "haxe" => nil, "reason" => "no_position" }
    ], document["frames"]
  end

  def test_the_error_page_keeps_a_frame_that_rails_can_open
    HXRuby::ErrorPositions::ErrorPage.map = @map
    location = Struct.new(:path, :lineno, :to_s).new(path("app/models/todo.rb"), 3, "#{@root}/app/models/todo.rb:3:in 'Todo#trim'")
    frame = HXRuby::ErrorPositions::ErrorPage.annotated(location)
    assert_equal "#{@root}/app/models/todo.rb:3 (src/models/Todo.hx:17):in 'Todo#trim'", "#{frame}"
    assert_equal [path("app/models/todo.rb"), 3], [frame.path, frame.lineno]
    other = Struct.new(:to_s).new("/usr/lib/set.rb:3")
    assert_same other, HXRuby::ErrorPositions::ErrorPage.annotated(other)
  end

  private

  def path(name)
    File.join(@root, name)
  end

  def write(name, content)
    FileUtils.mkdir_p(File.dirname(path(name)))
    File.write(path(name), content)
  end

  def entry(name, sources, lines)
    { "sha256" => Digest::SHA256.file(path(name)).hexdigest, "sources" => sources, "lines" => lines }
  end

  def write_map(line: 17)
    write("tmp/hxruby/source_map.json", JSON.generate(
      "version" => 1, "root" => "../..", "files" => {
        "app/models/todo.rb" => entry("app/models/todo.rb", ["src/models/Todo.hx", "src/shared/Rules.hx"], [[2, 15], [3, line], [4, 4, 1]]),
        "app/views/todos/index.html.erb" => entry("app/views/todos/index.html.erb", ["src/views/TodoIndex.hx"], [[2, 9]])
      }
    ))
  end
end
