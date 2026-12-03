# frozen_string_literal: true

# The parity gate selects the repository reference bundle. Fail instead of
# letting Bundler search parent directories for another Gemfile.
unless ENV["BUNDLE_GEMFILE"]
  abort "The migration parity application needs BUNDLE_GEMFILE from scripts/ci/migration-adoption-sqlite-parity.js."
end

require "bundler/setup"
