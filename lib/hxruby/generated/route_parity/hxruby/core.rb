# frozen_string_literal: true

# The route parity tool is compiled from Haxe, and the compiler writes its own
# copy of the HXRuby runtime next to it. That copy is byte-identical to the
# gem's runtime/hxruby/core.rb (test:route-parity-dogfood checks this), so the
# tool loads the gem's file instead. Loading both defined each runtime constant
# twice and printed "already initialized constant HXRuby::..." on every
# bin/rails and rake command in an app that uses the gem.
require_relative "../../../core"
