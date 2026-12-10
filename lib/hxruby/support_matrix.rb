# frozen_string_literal: true

require "json"
require "rbconfig"
require "rubygems"

module HXRuby
  # Reads the packaged compatibility contract and produces actionable doctor
  # diagnostics without turning unverified environments into hidden support.
  module SupportMatrix
    PATH = File.expand_path("support_matrix.json", __dir__)
    DATA = JSON.parse(File.read(PATH)).freeze

    # ActiveSupport releases whose ActiveSupport::JSON.decode fails under json 3,
    # which takes JSON.parse options only as keywords and rejects unknown ones.
    # Rails decodes JSON cookies and messages, the encrypted session cookie among
    # them, with that method. Each entry: the failing range, why, and the fix.
    # Rails 7.2.4 and 8.1.4 call JSON.parse correctly. 8.0.5.2, the newest 8.0
    # release on 2026-12-10, still passes `quirks_mode: true`; a later 8.0 release
    # is not assumed to fail until it is checked.
    JSON3_INCOMPATIBLE_ACTIVESUPPORT = [
      [
        Gem::Requirement.new("< 7.2.4"),
        "passes the quirks_mode option, which json 3 rejects as an unknown keyword",
        "upgrade to Rails 7.2.4 or later"
      ],
      [
        Gem::Requirement.new(">= 8.0", "<= 8.0.5.2"),
        "passes the quirks_mode option, which json 3 rejects as an unknown keyword",
        "no Rails 8.0 release fixes this yet, so upgrade to Rails 8.1.4 or later"
      ],
      [
        Gem::Requirement.new(">= 8.1", "< 8.1.4"),
        "passes JSON.parse its options as a positional Hash, which json 3 rejects with ArgumentError (given 2, expected 1)",
        "upgrade to Rails 8.1.4 or later"
      ]
    ].freeze

    module_function

    def ruby_error(version = RUBY_VERSION)
      minimum = DATA.dig("ruby", "minimumVersion")
      return nil if Gem::Version.new(version) >= Gem::Version.new(minimum)

      branch = version_branch(version)
      known = DATA.fetch("ruby").fetch("knownUnsupported").find { |entry| entry.fetch("version") == branch }
      detail = known ? " #{known.fetch("reason")}" : ""
      "Ruby #{version} is below the required minimum #{minimum}.#{detail}"
    rescue ArgumentError
      "Ruby version #{version.inspect} could not be parsed; expected Ruby >= #{minimum}"
    end

    def ruby_warning(version = RUBY_VERSION, engine = RUBY_ENGINE)
      branch = version_branch(version)
      return nil if engine == DATA.dig("ruby", "engine") && supported_ruby_branches.include?(branch)

      "Ruby #{version} (#{engine}) is outside the tested MRI branches #{supported_ruby_branches.join(", ")}; it may work but is unverified"
    end

    # Node follows the Ruby policy: the minimum is enforced, and a line that no
    # canonical lane exercises produces a warning instead of a rejection.
    def node_error(version)
      normalized = version.to_s.strip.delete_prefix("v")
      minimum = DATA.dig("node", "minimumVersion")
      return nil if Gem::Version.new(normalized) >= Gem::Version.new(minimum)

      "Node.js #{normalized} is below the required minimum #{minimum} (supported range #{DATA.dig("node", "supportedRange")})"
    rescue ArgumentError
      "Node.js version #{version.inspect} could not be parsed; expected #{DATA.dig("node", "supportedRange")}"
    end

    def node_warning(version)
      normalized = version.to_s.strip.delete_prefix("v")
      return nil if tested_node_lines.include?(Gem::Version.new(normalized).segments.first.to_s)

      "Node.js #{normalized} is outside the tested Node.js lines #{tested_node_lines.join(", ")}; it may work but is unverified"
    rescue ArgumentError
      nil
    end

    def haxe_error(version)
      normalized = version.to_s.strip
      supported = DATA.dig("haxe", "supportedVersions")
      return nil if supported.include?(normalized)

      "Haxe #{normalized} is unsupported; install Haxe #{supported.join(" or ")}"
    end

    def rails_warning(version)
      normalized = version.to_s.strip
      verified_line = DATA.dig("railsHx", "verifiedRuntime", "railsLine")
      verified = DATA.dig("railsHx", "verifiedRuntime", "railsVersion")
      return nil if version_branch(normalized) == verified_line

      "Rails #{normalized} is outside the verified RailsHx stable line (Rails #{verified_line}, exercised at #{verified}); it may work but is unverified"
    end

    # A warning, not an error: the application still boots, and the failure
    # surfaces only when Rails decodes JSON. Prerelease versions count as their
    # release (8.1.0.rc1 as 8.1.0, json 3.0.0.rc1 as json 3).
    def json_activesupport_warning(activesupport_version, json_version)
      # Gem::Version reads "" as "0", so a missing version must stop here.
      return nil if activesupport_version.to_s.empty? || json_version.to_s.empty?
      return nil if Gem::Version.new(json_version.to_s).release < Gem::Version.new("3")

      activesupport = Gem::Version.new(activesupport_version.to_s).release
      _, problem, fix = JSON3_INCOMPATIBLE_ACTIVESUPPORT.find { |requirement, _, _| requirement.satisfied_by?(activesupport) }
      return nil unless problem

      "ActiveSupport #{activesupport_version} with json #{json_version}: ActiveSupport::JSON.decode #{problem}, " \
        "so Rails cannot read JSON cookies such as the encrypted session cookie; #{fix}, or keep json below 3 (gem \"json\", \"< 3\")"
    rescue ArgumentError
      nil
    end

    def platform_warning(host_os = RbConfig::CONFIG.fetch("host_os"), host_cpu = RbConfig::CONFIG.fetch("host_cpu"))
      canonical = DATA.fetch("canonicalPlatform")
      os_matches = host_os.downcase.include?(canonical.fetch("os"))
      cpu_matches = ["x86_64", "amd64"].include?(host_cpu.downcase)
      return nil if os_matches && cpu_matches

      "#{host_cpu}-#{host_os} is outside the canonical #{canonical.fetch("runner")} #{canonical.fetch("architecture")} evidence lane"
    end

    def supported_ruby_branches
      DATA.dig("ruby", "branches").map { |entry| entry.fetch("version") }
    end

    def tested_node_lines
      DATA.dig("node", "lines").map { |entry| entry.fetch("version") }
    end

    def version_branch(version)
      components = version.to_s.split(".")
      components.first(2).join(".")
    end

    private_class_method :version_branch
  end
end
