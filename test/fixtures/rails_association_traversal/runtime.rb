# Runs the generated relation loops of `reports.PostDigest` against real
# ActiveRecord and in-memory SQLite.
#
# The snapshot owns the generated shape (`relation.each do |post|`). This
# script owns what a snapshot cannot show: each loop visits the right rows in
# order, `next`/`break`/`return` stop where the Haxe source says, the relation
# is queried once, and the rows equal what the generic `HXRuby.iterator`
# bridge (the lowering used before `@:rubyEnumerable`) reads.
output_root = File.expand_path(ARGV.fetch(0))

require "active_record"
require "sqlite3"

ActiveRecord::Base.establish_connection(adapter: "sqlite3", database: ":memory:")
ActiveRecord::Schema.verbose = false

class ApplicationRecord < ActiveRecord::Base
  self.abstract_class = true
end

ActiveRecord::Schema.define do
  create_table :authors do |table|
    table.string :name, null: false
  end

  create_table :posts do |table|
    table.string :title, null: false
    table.boolean :is_published, null: false, default: false
    table.integer :author_id, null: false
    table.integer :reviewer_id
  end

  create_table :profiles do |table|
    table.string :bio, null: false
    table.integer :author_id, null: false
  end
end

require File.join(output_root, "app/lib/railshx/runtime/hxruby/core")
require File.join(output_root, "app/models/author")
require File.join(output_root, "app/models/post")
require File.join(output_root, "app/models/profile")
require File.join(output_root, "app/lib/railshx/generated/reports/post_digest")

def check(label, actual, expected)
  raise "#{label}: got #{actual.inspect}, expected #{expected.inspect}" unless actual == expected

  puts "ok #{label}"
end

# Counts the SELECT statements on `posts` that the block runs.
def post_selects
  count = 0
  counter = lambda do |_name, _start, _finish, _id, payload|
    count += 1 if payload[:sql].start_with?("SELECT") && payload[:sql].include?('"posts"')
  end
  ActiveSupport::Notifications.subscribed(counter, "sql.active_record") { yield }
  count
end

author = Author.create!(name: "Ada")
other_author = Author.create!(name: "Grace")
first = Post.create!(title: "one", is_published: true, author_id: author.id)
Post.create!(title: "two", is_published: true, author_id: author.id)
draft = Post.create!(title: "three", is_published: false, author_id: author.id)
Post.create!(title: "four", is_published: true, author_id: author.id)
Post.create!(title: "elsewhere", is_published: false, author_id: other_author.id)
published_only = Author.create!(name: "Lin")
Post.create!(title: "solo", is_published: true, author_id: published_only.id)
nobody = Author.create!(name: "Empty")

digest = Reports::PostDigest

# `continue` skips one row and the loop goes on.
check("continue", digest.other_titles(author, first), ["two", "three", "four"])
# `break` stops at the first unpublished row.
check("break", digest.titles_before_first_draft(author), ["one", "two"])
check("break never taken", digest.titles_before_first_draft(published_only), ["solo"])
# `return` leaves the method from inside the block.
check("return", digest.first_draft(author), draft)
check("return fallthrough", digest.first_draft(published_only), nil)
# The comprehension is `map`.
check("map", digest.titles(author), ["one", "two", "three", "four"])
# Each closure keeps the row of its own pass.
check("closures", digest.title_readers(author).map(&:call), ["one", "two", "draft: three", "four"])
# No rows: no pass.
check("empty", [digest.other_titles(nobody, first), digest.titles(nobody), digest.first_draft(nobody)], [[], [], nil])

# One query for each loop, even when `break` or `return` ends it early.
check("one query: each", post_selects { digest.other_titles(author, first) }, 1)
check("one query: break", post_selects { digest.titles_before_first_draft(author) }, 1)
check("one query: return", post_selects { digest.first_draft(author) }, 1)
check("one query: map", post_selects { digest.titles(author) }, 1)

# The generic bridge reads a relation through `length` and `[index]`. It must
# give the rows that `each` gives, in the same order, with one query.
relation = author.reload.posts.order(id: :asc)
bridged = []
bridge_queries = post_selects do
  iterator = HXRuby.iterator(relation)
  bridged << iterator.next_() while iterator.has_next()
end
check("bridge rows equal each rows", bridged, author.reload.posts.order(id: :asc).each.to_a)
check("bridge is one query", bridge_queries, 1)
