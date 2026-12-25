require "test_helper"

class NoteMailerTest < ActionMailer::TestCase
  test "a mail has the language of its request" do
    mail = I18n.with_locale(:de) { NoteMailer.with(name: "<i>Ada</i>").created.message }

    assert_equal "Notiz für <i>Ada</i>", mail.subject
    assert_includes mail.html_part.body.decoded, "Hallo <b>&lt;i&gt;Ada&lt;/i&gt;</b>"
  end
end
