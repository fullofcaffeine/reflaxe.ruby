# frozen_string_literal: true

ENV["MT_NO_PLUGINS"] = "1"

require "minitest/autorun"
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

  def test_node_diagnostics_enforce_the_declared_major_range
    assert_nil HXRuby::SupportMatrix.node_error("v22.14.0")
    assert_nil HXRuby::SupportMatrix.node_error("22.23.1")
    assert_includes HXRuby::SupportMatrix.node_error("22.13.1"), ">=22.14.0 <23"
    assert_includes HXRuby::SupportMatrix.node_error("23.0.0"), ">=22.14.0 <23"
    assert_includes HXRuby::SupportMatrix.node_error("unknown"), "could not be parsed"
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

  def test_noncanonical_platform_is_reported_as_unverified
    assert_nil HXRuby::SupportMatrix.platform_warning("linux-gnu", "x86_64")
    warning = HXRuby::SupportMatrix.platform_warning("darwin24", "arm64")
    assert_includes warning, "outside the canonical ubuntu-24.04 x86_64 evidence lane"
  end
end
