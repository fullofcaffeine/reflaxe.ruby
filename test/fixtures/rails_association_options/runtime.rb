# Runs the generated models of this fixture against real ActiveRecord and
# in-memory SQLite, on the tables of the generated migration.
#
# The snapshot owns the generated text. This script owns what only Rails can
# show: the counters and timestamps change, the String key finds its rows, the
# polymorphic side loads the right model, and each option that the compiler
# rejects fails, or does nothing, in Rails too.
output_root, inflections_file = ARGV.map { |path| File.expand_path(path) }

require "active_record"
require "sqlite3"
require "json"

ActiveRecord::Base.establish_connection(adapter: "sqlite3", database: ":memory:")
ActiveRecord::Schema.verbose = false
ActiveRecord::Migration.verbose = false

class ApplicationRecord < ActiveRecord::Base
  self.abstract_class = true
end

require Dir[File.join(output_root, "db/migrate/*_create_library.rb")].fetch(0)
CreateLibrary.new.migrate(:up)
require File.join(output_root, "app/lib/railshx/runtime/hxruby/core")
Dir[File.join(output_root, "app/models/*.rb")].sort.each { |file| require file }
require File.join(output_root, "app/lib/railshx/runtime/haxe_std/std")
require File.join(output_root, "app/lib/railshx/generated/reports/comment_digest")

DIGEST = Reports::CommentDigest

def check(label, actual, expected)
  raise "#{label}: got #{actual.inspect}, expected #{expected.inspect}" unless actual == expected

  puts "ok #{label}"
end

def raises(label, error)
  yield
  raise "#{label}: nothing was raised"
rescue error
  puts "ok #{label}"
end

old = Time.utc(2020, 1, 1)
author = Author.create!(handle: "ada")
post = Post.create!(title: "Notes", author_handle: "ada")
photo = Photo.create!(title: "Engine")

check("primaryKey finds the target by its String key", post.author, author)
check("primaryKey finds the rows of the has_many", author.posts.to_a, [post])
check("counterCache: true counts in posts_count", author.reload.posts_count, 1)
check("touch with a column name sets that column", author.last_post_at.nil?, false)
author.update_columns(posts_count: 41)
check("size reads the counter of the has_many", DIGEST.post_count(author.reload), 41)

[post, photo].each { |row| row.update_columns(updated_at: old) }
first = DIGEST.add(post, "first")
DIGEST.add(photo, "second")
check("the polymorphic row has the type", first.commentable_type, "Post")
check("the polymorphic counter is on each target", [post.reload.comments_count, photo.reload.comments_count], [1, 1])
check("the polymorphic touch is on each target", [post, photo].all? { |row| row.updated_at > old }, true)
check("criteria take the target record", [DIGEST.count_for(post), DIGEST.count_for(photo)], [1, 1])
check("includes loads both target models", DIGEST.titles, ["Notes", "Engine"])
check("a downcast reaches one target model", DIGEST.author_handle(first), "ada")
check("a through association finds its source without the option", DIGEST.comment_bodies(author), ["first"])
check("update takes the target record", [DIGEST.move(first, photo), first.reload.commentable], [true, photo])
check("a downcast to another model gives null", DIGEST.author_handle(first), nil)

photo.update_columns(updated_at: old)
License.create!(photo: photo).tap { |license| photo.license = license }
photo.save!
license = photo.license
license.update_columns(updated_at: old)
photo.update!(title: "Engine 2")
check("touch on a has_one updates the target", license.reload.updated_at > old, true)

# What Rails does with the declarations that the compiler refuses.
raises("Rails cannot join a polymorphic association", ActiveRecord::EagerLoadPolymorphicError) { Comment.eager_load(:commentable).to_a }

class WrongSource < ApplicationRecord
  self.table_name = "authors"
  has_many :posts, primary_key: "handle", foreign_key: "author_handle"
  has_many :readers, through: :posts
end
raises("Rails finds no source for the through association", ActiveRecord::HasManyThroughSourceAssociationNotFoundError) { WrongSource.first.readers.to_a }

class OneOfMany < ApplicationRecord
  self.table_name = "authors"
  has_many :posts, primary_key: "handle", foreign_key: "author_handle"
  has_one :comment, through: :posts, source: :comments
end
raises("Rails refuses a has_one through a collection", ActiveRecord::HasOneThroughCantAssociateThroughCollection) { OneOfMany.first.comment }

class ThroughFirst < ApplicationRecord
  self.table_name = "authors"
  has_many :comments, through: :posts
  has_many :posts, primary_key: "handle", foreign_key: "author_handle"
end
raises("Rails refuses through before its association", ActiveRecord::HasManyThroughOrderError) { ThroughFirst.first.comments.to_a }

class OwnInverse < ApplicationRecord
  self.table_name = "authors"
  has_many :posts, class_name: "OwnInverse", inverse_of: :posts
end
raises("Rails refuses an association that is its own inverse", ActiveRecord::InverseOfAssociationRecursiveError) { OwnInverse.first.posts.to_a }

class WrongCounter < ApplicationRecord
  self.table_name = "posts"
  belongs_to :author, primary_key: "handle", foreign_key: "author_handle", counter_cache: :missing_count
end
raises("Rails fails on create with a missing counter column", ActiveRecord::StatementInvalid) { WrongCounter.create!(title: "x", author_handle: "ada") }

# `RailsInflections` is a copy of the frozen rules of Active Support.
words = JSON.parse(File.read(inflections_file))
drift = words.reject { |word, singular, plural| word.singularize == singular && word.pluralize == plural }
check("RailsInflections equals Active Support for #{words.size} words", drift, [])

# The generators use a Ruby copy of the same rules when they run without Rails.
require File.expand_path("../../../lib/hxruby/generators/inflections", __dir__)
copy = HXRuby::Generators::Inflections
drift = words.reject { |word, singular, plural| copy.default_singularize(word) == singular && copy.default_pluralize(word) == plural }
check("the rules of the generators equal Active Support", drift, [])
