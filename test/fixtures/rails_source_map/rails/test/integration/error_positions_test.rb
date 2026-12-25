require "test_helper"
require "json"

ActiveRecord::Schema.verbose = false
ActiveRecord::Schema.define { create_table(:notes, force: true) { |t| t.string :title } }

# What Rails shows for an error in compiled code: the log, the error page and the
# backtrace of a failed test. EXPECTED_POSITIONS comes from scripts/ci/source-map.js.
class ErrorPositionsTest < ActionDispatch::IntegrationTest
  EXPECTED = JSON.parse(ENV.fetch("EXPECTED_POSITIONS"))

  test "the error page and the log name the Haxe line of a controller action" do
    assert_shown "/action", "app/controllers/notes_controller.rb" => "raise:action"
  end

  test "a model method and the action that calls it" do
    assert_shown "/model", "app/models/note.rb" => "raise:model", "app/controllers/notes_controller.rb" => "at:model"
  end

  test "a plain class and the block that calls it" do
    assert_shown "/helper", "app/lib/railshx/generated/helpers/failure.rb" => "raise:helper", "app/controllers/notes_controller.rb" => "at:helper"
  end

  test "a view and its partial" do
    assert_shown "/view",
                 "app/models/note.rb" => "raise:view",
                 "app/views/notes/_note.html.erb" => "at:partial",
                 "app/views/notes/view.html.erb" => "at:page",
                 "app/controllers/notes_controller.rb" => "at:view"
  end

  test "a job and a mailer" do
    assert_frames cleaned { CountNotesJob.perform_now(3) }, "app/jobs/count_notes_job.rb" => "raise:job"
    assert_frames cleaned { NoteMailer.with(note: Note.new(title: "kite")).created.message.to_s },
                  "app/models/note.rb" => "raise:mailer", "app/views/note_mailer/created.text.erb" => "at:mail_view",
                  "app/mailers/note_mailer.rb" => "at:mailer"
  end

  test "the exception keeps the backtrace of Ruby" do
    error = assert_raises(StandardError) { CountNotesJob.perform_now(3) }
    assert_no_match(/\.hx/, error.backtrace.join("\n"))
    assert_no_match(/\.hx/, error.backtrace_locations.join("\n"))
  end

  test "an edited Ruby file shows its Ruby line alone" do
    path = Rails.root.join("app/jobs/count_notes_job.rb")
    original = path.read
    path.write("#{original}\n# edited\n")
    assert_no_match(/\.hx/, cleaned { CountNotesJob.perform_now(3) }.join("\n"))
  ensure
    path.write(original)
  end

  test "a broken or missing map changes nothing" do
    path = Rails.root.join("tmp/hxruby/source_map.json")
    original = path.read
    ["{", "", nil].each do |content|
      content ? path.write(content) : path.delete
      frames = cleaned { CountNotesJob.perform_now(3) }
      assert_match(%r{\Aapp/jobs/count_notes_job\.rb:\d+:in }, frames.first)
      get "/action"
      assert_response :internal_server_error
      assert_no_match(/NotesController\.hx/, response.body)
    end
  ensure
    path.write(original)
  end

  private

  # Frame text on the error page: `path:line (haxe file:line)`.
  def assert_shown(url, expected)
    path = Rails.root.join("log/test.log")
    start = path.size
    get url
    assert_response :internal_server_error
    log = path.binread.byteslice(start..).force_encoding(Encoding::UTF_8)
    # The page also has a hidden text to copy, which the backtrace cleaner writes.
    # A reader sees the links of the frame list.
    page = CGI.unescapeHTML(response.body.scan(%r{<a class="trace-frames[^>]*>(.*?)</a>}m).join("\n"))
    expected.each do |ruby, mark|
      shown = %r{#{Regexp.escape(ruby)}:\d+ \(#{Regexp.escape(EXPECTED.fetch(mark))}\)}
      assert_match shown, page, "error page of #{url}"
      assert_match shown, log, "log of #{url}"
    end
  end

  def assert_frames(frames, expected)
    expected.each do |ruby, mark|
      assert frames.any? { |frame| frame.match?(%r{\A#{Regexp.escape(ruby)}:\d+ \(#{Regexp.escape(EXPECTED.fetch(mark))}\)(:in |\z)}) }, "#{mark}: #{frames.first(6)}"
    end
  end

  def cleaned(&)
    error = assert_raises(StandardError, &)
    Rails.backtrace_cleaner.clean(error.backtrace)
  end
end
