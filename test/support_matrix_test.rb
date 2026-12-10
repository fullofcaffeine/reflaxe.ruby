# frozen_string_literal: true

ENV["MT_NO_PLUGINS"] = "1"

require "date"
require "minitest/autorun"
require "open3"
require "hxruby/generators/migration_parser_profile"
require "hxruby/support_matrix"

class SupportMatrixTest < Minitest::Test
  def test_packaged_schema_and_current_runtime_contract
    assert_equal 1, HXRuby::SupportMatrix::DATA.fetch("schemaVersion")
    assert_equal "stable 1.x", HXRuby::SupportMatrix::DATA.dig("maturity", "rubyhx")
    assert_equal "stable 1.x", HXRuby::SupportMatrix::DATA.dig("maturity", "railshx")
    assert_equal "stable", HXRuby::SupportMatrix::DATA.dig("railsHx", "status")
    assert_equal ["3.3", "3.4", "4.0"], HXRuby::SupportMatrix.supported_ruby_branches
    assert_equal [">= 7.0"], HXRuby::SupportMatrix::DATA.dig("railsHx", "fixtureDependencyRequirements")
    assert_equal "8.1", HXRuby::SupportMatrix::DATA.dig("railsHx", "verifiedRuntime", "railsLine")
    assert_equal "8.1.4.1", HXRuby::SupportMatrix::DATA.dig("railsHx", "verifiedRuntime", "railsVersion")
  end

  def test_ruby_diagnostics_enforce_the_minimum_and_warn_outside_tested_branches
    assert_nil HXRuby::SupportMatrix.ruby_error("3.3.11")
    assert_nil HXRuby::SupportMatrix.ruby_error("3.4.10")
    assert_nil HXRuby::SupportMatrix.ruby_error("4.0.5")

    eol = HXRuby::SupportMatrix.ruby_error("3.2.11")
    assert_includes eol, "below the required minimum"
    assert_includes eol, "reached end of life"

    assert_nil HXRuby::SupportMatrix.ruby_error("4.1.0")
    assert_nil HXRuby::SupportMatrix.ruby_warning("3.4.10", "ruby")
    assert_includes HXRuby::SupportMatrix.ruby_warning("4.1.0", "ruby"), "may work but is unverified"
    assert_includes HXRuby::SupportMatrix.ruby_warning("3.4.10", "jruby"), "may work but is unverified"
  end

  def test_gem_installation_enforces_only_the_ruby_minimum
    specification = Gem::Specification.load(File.expand_path("../hxruby.gemspec", __dir__))
    refute specification.required_ruby_version.satisfied_by?(Gem::Version.new("3.2.11"))
    assert specification.required_ruby_version.satisfied_by?(Gem::Version.new("3.3.11"))
    assert specification.required_ruby_version.satisfied_by?(Gem::Version.new("3.4.10"))
    assert specification.required_ruby_version.satisfied_by?(Gem::Version.new("4.0.5"))
    assert specification.required_ruby_version.satisfied_by?(Gem::Version.new("4.1.0"))
  end

  # An exact prism pin on the gem would stop any application that needs another
  # prism from bundling hxruby. The pin belongs to the parser, which checks it
  # when migration adoption runs.
  def test_gem_declares_no_runtime_dependencies
    specification = Gem::Specification.load(File.expand_path("../hxruby.gemspec", __dir__))

    assert_empty specification.runtime_dependencies.map { |dependency| [dependency.name, dependency.requirement.to_s] }
  end

  def test_migration_parser_profile_is_exact_and_lazy
    profile = HXRuby::SupportMatrix::DATA.fetch("migrationParser")

    assert_equal "prism", profile.fetch("gem")
    assert_equal "1.9.0", profile.fetch("version")
    assert_equal "3.3", profile.fetch("rubySyntaxVersion")
    assert_equal "railshx-migration-prism-v1", profile.fetch("parserIdentity")
    assert_equal "railshx-migration-catalog-v1", profile.fetch("catalogIdentity")
    assert_equal "lazy", profile.fetch("loading")
    assert_equal "application-opt-in", profile.fetch("gemDependency")
    assert_equal profile.fetch("version"), HXRuby::Generators::MigrationParserProfile::PRISM_VERSION
  end

  def test_node_diagnostics_enforce_the_minimum_and_warn_outside_tested_lines
    assert_nil HXRuby::SupportMatrix.node_error("v22.14.0")
    assert_nil HXRuby::SupportMatrix.node_error("22.23.1")
    assert_nil HXRuby::SupportMatrix.node_error("v24.22.3")
    assert_nil HXRuby::SupportMatrix.node_error("26.1.0")
    assert_includes HXRuby::SupportMatrix.node_error("22.13.1"), "below the required minimum 22.14.0"
    assert_includes HXRuby::SupportMatrix.node_error("20.19.3"), ">=22.14.0"
    assert_includes HXRuby::SupportMatrix.node_error("unknown"), "could not be parsed"

    assert_nil HXRuby::SupportMatrix.node_warning("v22.14.0")
    assert_nil HXRuby::SupportMatrix.node_warning("24.22.3")
    assert_includes HXRuby::SupportMatrix.node_warning("23.11.1"), "outside the tested Node.js lines 22, 24"
    assert_includes HXRuby::SupportMatrix.node_warning("v26.1.0"), "may work but is unverified"
  end

  def test_browser_and_production_lanes_use_a_primary_ruby_branch
    representative = HXRuby::SupportMatrix::DATA.dig(
      "railsHx", "verifiedRuntime", "browserAndProductionRepresentativeRubyBranch"
    )
    branch = HXRuby::SupportMatrix::DATA.dig("ruby", "branches").find { |entry| entry.fetch("version") == representative }

    assert_equal "3.4", representative
    assert_equal "primary", branch.fetch("status")
  end

  # The date gate must name what to remove. This rehearses the day after the
  # earliest support end date in the matrix, whichever entry that is.
  def test_expired_support_names_the_entries_to_remove
    ruby = HXRuby::SupportMatrix::DATA.dig("ruby", "branches").map { |entry| ["Ruby #{entry.fetch("version")}", entry.fetch("supportEndsOn")] }
    node = HXRuby::SupportMatrix::DATA.dig("node", "lines").map { |entry| ["Node.js #{entry.fetch("version")}", entry.fetch("supportEndsOn")] }
    label, ends_on = (ruby + node).min_by(&:last)
    day_after = (Date.iso8601(ends_on) + 1).iso8601

    output, status = run_support_matrix_check("SUPPORT_MATRIX_TODAY" => day_after)

    refute status.success?, output
    assert_includes output, "#{label}: support ends on #{ends_on}."
    assert_includes output, "lib/hxruby/support_matrix.json: remove"
    assert_includes output, ".github/workflows/ci.yml"
    assert_includes output, "docs/compatibility-matrix.md#lifecycle-retirement"
  end

  def test_support_date_rehearsal_cannot_move_backward
    output, status = run_support_matrix_check("SUPPORT_MATRIX_TODAY" => "2000-01-01")

    refute status.success?, output
    assert_includes output, "must not be earlier than today"
  end

  def run_support_matrix_check(env)
    Open3.capture2e(env, "node", "scripts/ci/support-matrix-check.js", chdir: File.expand_path("..", __dir__))
  end

  def test_haxe_and_rails_diagnostics_match_actual_evidence
    assert_nil HXRuby::SupportMatrix.haxe_error("4.3.7")
    assert_includes HXRuby::SupportMatrix.haxe_error("4.4.0"), "unsupported"
    assert_nil HXRuby::SupportMatrix.rails_warning("8.1.4.1")
    assert_nil HXRuby::SupportMatrix.rails_warning("8.1.4")
    assert_includes HXRuby::SupportMatrix.rails_warning("7.2.3.1"), "verified RailsHx stable line"
    assert_includes HXRuby::SupportMatrix.rails_warning("7.2.3.1"), "may work but is unverified"
    assert_includes HXRuby::SupportMatrix.rails_warning("8.2.0"), "may work but is unverified"
  end

  # The ranges come from ActiveSupport::JSON.decode in each release: 7.2.3.2
  # and 8.0.5.2 pass `quirks_mode: true`, 8.1.0 to 8.1.3.1 pass a positional
  # options Hash, and 7.2.4 and 8.1.4 call JSON.parse correctly.
  def test_json3_warning_names_the_activesupport_releases_that_cannot_decode
    [
      ["7.2.3.1", "3.2.0", "quirks_mode", "upgrade to Rails 7.2.4 or later"],
      ["7.2.3.2", "3.0.0", "quirks_mode", "upgrade to Rails 7.2.4 or later"],
      ["7.1.6", "3.2.0", "quirks_mode", "upgrade to Rails 7.2.4 or later"],
      ["8.0.0", "3.2.0", "quirks_mode", "no Rails 8.0 release fixes this yet"],
      ["8.0.5.2", "3.0.0.rc1", "quirks_mode", "no Rails 8.0 release fixes this yet"],
      ["8.1.0.rc1", "3.2.0", "positional Hash", "upgrade to Rails 8.1.4 or later"],
      ["8.1.0", "3.2.0", "positional Hash", "upgrade to Rails 8.1.4 or later"],
      ["8.1.3.1", "3.2.0", "given 2, expected 1", "upgrade to Rails 8.1.4 or later"]
    ].each do |activesupport, json, problem, fix|
      warning = HXRuby::SupportMatrix.json_activesupport_warning(activesupport, json)

      refute_nil warning, "ActiveSupport #{activesupport} with json #{json}"
      assert_includes warning, "ActiveSupport #{activesupport} with json #{json}"
      assert_includes warning, problem
      assert_includes warning, fix
      assert_includes warning, "session cookie"
      assert_includes warning, 'keep json below 3 (gem "json", "< 3")'
    end
  end

  def test_json3_warning_stays_silent_for_compatible_or_unknown_pairs
    [
      ["7.2.4", "3.2.0"],
      ["8.1.4", "3.2.0"],
      ["8.1.4.1", "3.2.0"],
      ["8.2.0", "3.2.0"],
      # Not checked yet: a later 8.0 release may carry the fix.
      ["8.0.5.3", "3.2.0"],
      ["8.1.3", "2.21.2"],
      ["7.2.3.1", "2.9.1"],
      [nil, "3.2.0"],
      ["8.1.3", nil],
      ["not a version", "3.2.0"]
    ].each do |activesupport, json|
      assert_nil HXRuby::SupportMatrix.json_activesupport_warning(activesupport, json), "ActiveSupport #{activesupport.inspect} with json #{json.inspect}"
    end
  end

  def test_noncanonical_platform_is_reported_as_unverified
    assert_nil HXRuby::SupportMatrix.platform_warning("linux-gnu", "x86_64")
    warning = HXRuby::SupportMatrix.platform_warning("darwin24", "arm64")
    assert_includes warning, "outside the canonical ubuntu-24.04 x86_64 evidence lane"
  end
end
