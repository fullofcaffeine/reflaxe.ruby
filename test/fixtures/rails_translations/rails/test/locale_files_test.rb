require "test_helper"
require "hxruby/locale_files"

# HXRuby::LocaleFiles reads the YAML files without the i18n gem. These tests
# compare its rules with the gem.
class LocaleFilesTest < ActiveSupport::TestCase
  VALUES = { text: "x", int: 2, float: 1.5 }.freeze

  test "each text takes exactly the values that its type has" do
    texts = files.send(:texts, files.shape)
    assert_operator texts.length, :>, 15
    texts.each do |key, text|
      values = text.values.to_h { |name, type| [name.to_sym, VALUES.fetch(type)] }
      I18n.t(key, raise: true, **values)
      values.each_key do |name|
        next if name == :count

        assert_raises(I18n::MissingInterpolationArgument, "#{key} without #{name}") { I18n.t(key, raise: true, **{ zz: 1 }, **values.except(name)) }
      end
    end
  end

  test "the names that the gem keeps for itself" do
    assert_empty I18n::RESERVED_KEYS.map(&:to_s) - HXRuby::LocaleFiles::RESERVED_VALUES
  end

  test "the HTML keys are those of Rails" do
    files.send(:texts, files.shape).each do |key, text|
      assert_equal ActiveSupport::HtmlSafeTranslation.send(:html_safe_translation_key?, key), text.html, key
    end
  end

  test "a gem adds its texts" do
    with_gem = HXRuby::LocaleFiles.new(root: Rails.root.to_s, gems: ["activerecord"])

    assert_equal I18n.t("activerecord.errors.messages.record_invalid", errors: "x"), "Validation failed: x"
    assert_equal({ "errors" => :text }, with_gem.shape.dig("activerecord", "errors", "messages", "record_invalid").values)
  end

  private

  def files
    @files ||= HXRuby::LocaleFiles.new(root: Rails.root.to_s)
  end
end
