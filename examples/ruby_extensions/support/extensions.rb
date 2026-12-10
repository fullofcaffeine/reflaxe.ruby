# Ruby side of examples/ruby_extensions: existing Ruby modules, a class and
# String monkey patches that the Haxe extension contracts in Main.hx and
# StringMonkeyPatch.hx describe. Nothing here knows about Haxe.
# `npm run test:ruby-extensions` copies this directory next to the generated
# main.rb, which loads it with `require_relative "./support/extensions"`.

module Sluggable
  def slug
    @title.downcase.gsub(' ', '-')
  end
end

module SlugSearch
  def find_by_slug(slug)
    new(slug.tr('-', ' '))
  end
end

class LegacyPost
  include Sluggable
  extend SlugSearch

  def initialize(title)
    @title = title
  end
end

module Decorated
  def decorated
    "decorated:#{@title}"
  end

  def build_label(value)
    "label:#{value}"
  end
end

module RawDecorated
  def raw_decorated
    "raw:#{@title}"
  end
end

class String
  def headline
    "headline:#{self}"
  end

  def surround(left, right)
    "#{left}#{self}#{right}"
  end
end
