#!/usr/bin/env ruby
# frozen_string_literal: true

# Writes src/reflaxe/ruby/rails/RailsActiveRecordClassMethodNames.hx: the names
# that `ActiveRecord::Base` already answers at class level.
#
# Why: a static variable of a `@:railsModel` class becomes a class-level
# `attr_accessor`. An accessor named `limit` or `count` would replace the
# ActiveRecord class method, so `RailsModelStatics` rejects such a name. The
# compiler cannot ask Rails at compile time, so the list is a checked-in
# snapshot of one Rails version.
#
# What is listed: every public, protected and private singleton method of
# `ActiveRecord::Base` (its own, plus those of Class, Module, Object and
# Kernel), after the class-level modules that a Rails application adds from
# Active Storage, Action Text and GlobalID. A writer `x=` is listed as `x`,
# because `attr_accessor :x` defines both. Names that are not a plain Ruby
# identifier (`[]`, `==`, `any?`, `find_by!`) cannot be an accessor name and
# are left out.
#
# Usage, after a Rails minor upgrade (needs the activerecord, activestorage,
# actiontext and globalid gems of one Rails version installed):
#
#   ruby scripts/ci/active-record-class-method-names.rb [RAILS_VERSION]
#
# RAILS_VERSION is a RubyGems requirement and defaults to "~> 8.1.0". The file
# records the exact version that produced it. Review the diff and commit it.

requirement = ARGV[0] || "~> 8.1.0"
gem "activerecord", requirement
require "active_record"
version = ActiveRecord.version.to_s
gem "activestorage", version
require "active_storage"
require "active_storage/attached"
require "active_storage/reflection"
gem "actiontext", version
require "action_text"
gem "globalid"
require "global_id"

base = ActiveRecord::Base
# The includes that the Rails engines run in `on_load(:active_record)`.
base.include(ActiveStorage::Attached::Model)
base.include(ActiveStorage::Reflection::ActiveRecordExtensions)
base.include(ActionText::Attribute)
base.include(GlobalID::Identification)

names = (base.methods + base.protected_methods + base.private_methods)
  .map { |name| name.to_s.delete_suffix("=") }
  .grep(/\A[a-z_][a-z0-9_]*\z/)
  .uniq
  .sort

lines = []
line = +""
names.each do |name|
  if line.length + name.length + 1 > 96
    lines << line
    line = +""
  end
  line << " " unless line.empty?
  line << name
end
lines << line unless line.empty?

output = <<~HAXE
  package reflaxe.ruby.rails;

  #if (macro || reflaxe_runtime)
  /**
  	Generated data: do not edit by hand.

  	The class-level method names of `ActiveRecord::Base` in Rails #{version}
  	on Ruby #{RUBY_VERSION} (#{names.length} names), written by
  	`ruby scripts/ci/active-record-class-method-names.rb`. That script
  	documents what is listed and how to refresh the list.
  	`RailsModelStatics` is the only reader.
  **/
  class RailsActiveRecordClassMethodNames {
  	/** The Rails version that the list was read from. **/
  	public static inline final RAILS_VERSION = "#{version}";

  	/** The names, sorted and separated by whitespace. **/
  	public static final NAMES = "#{lines.join("\n")}";
  }
  #end
HAXE

path = File.expand_path("../../src/reflaxe/ruby/rails/RailsActiveRecordClassMethodNames.hx", __dir__)
File.write(path, output)
puts "Wrote #{names.length} ActiveRecord #{version} class method names to #{path}"
