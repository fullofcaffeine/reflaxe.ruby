# Runs the typed queries of this fixture on real ActiveRecord.
#
# The snapshot owns the generated text. This script owns what only a database
# can show: the rows, the Ruby type of each value, the number of queries, that
# a value never becomes SQL text, and that Rails fails on what the compiler
# rejects.
#
# The database is SQLite in memory. TYPED_QUERIES_DATABASE_URL selects another one for a
# manual run; the script then drops and creates the three tables of the fixture.
output_root = File.expand_path(ARGV.fetch(0))

require "active_record"

url = ENV["TYPED_QUERIES_DATABASE_URL"].to_s
ActiveRecord::Base.establish_connection(url.empty? ? { adapter: "sqlite3", database: ":memory:" } : url)
ActiveRecord::Schema.verbose = false
ActiveRecord::Migration.verbose = false

class ApplicationRecord < ActiveRecord::Base
  self.abstract_class = true
end

%i[invoices reps customers].each { |table| ActiveRecord::Base.connection.drop_table(table, if_exists: true) }
require Dir[File.join(output_root, "db/migrate/*_create_billing.rb")].fetch(0)
CreateBilling.new.migrate(:up)
%w[core maps hx_exception].each { |file| require File.join(output_root, "app/lib/railshx/runtime/hxruby", file) }
Dir[File.join(output_root, "app/models/*.rb")].sort.each { |file| require file }
%w[invoice_report revenue_report].each { |file| require File.join(output_root, "app/lib/railshx/generated/reports", file) }

LIST = Reports::InvoiceReport
REVENUE = Reports::RevenueReport

def check(label, actual, expected)
  raise "#{label}: got #{actual.inspect}, expected #{expected.inspect}" unless actual == expected

  puts "ok #{label}"
end

def raises(label, error, text)
  yield
  raise "#{label}: nothing was raised"
rescue error => e
  raise "#{label}: #{e.message}" unless e.message.include?(text)

  puts "ok #{label}"
end

def queries
  sql = []
  subscriber = ActiveSupport::Notifications.subscribe("sql.active_record") { |*, payload| sql << payload[:sql] unless payload[:name] == "SCHEMA" }
  yield
  sql
ensure
  ActiveSupport::Notifications.unsubscribe(subscriber)
end

def day(text)
  Date.iso8601(text)
end

INJECTION = "' OR 1=1 --"
ada = Customer.create!(name: "Ada")
bob = Customer.create!(name: "Bob", archived: true)
Customer.create!(name: "Cy")
rae = Rep.create!(name: "Rae")
Invoice.create!(number: "A-1", status: "sent", issued_on: day("2026-01-05"), total_cents: 1000, tax_rate: 0.25, region: "EU", customer: ada, rep: rae)
Invoice.create!(number: "A-2", status: "paid", issued_on: day("2026-02-05"), paid_at: Time.utc(2026, 2, 6, 10), total_cents: 501, tax_rate: 0.5, region: "EU", customer: ada, disputed: true)
Invoice.create!(number: "B-1", status: "draft", issued_on: day("2026-02-05"), total_cents: 70, tax_rate: 0.5, customer: bob, rep: rae)

# Joined filters, orders, and columns.
sql = queries { check("a joined filter with a joined order", LIST.page("Ada"), ["Ada A-1", "Ada A-2"]) }
check("the page loads its customers in one query", sql.length, 1)
check("a filter value is not SQL", LIST.page(INJECTION), [])
rows = LIST.rows
check("columns of three models", rows.map { |row| row.values_at("customer", "number", "status") }, [%w[Ada A-1 sent], %w[Ada A-2 paid], %w[Bob B-1 draft]])
check("a left join gives null", rows.map { |row| row["rep"] }, ["Rae", nil, "Rae"])
check("a joined Bool is a Bool", rows.map { |row| row["archived"] }, [false, false, true])
check("a nullable time column", rows.map { |row| row["paidAt"] }, [nil, Time.utc(2026, 2, 6, 10), nil])
check("a path of two associations", LIST.reps_of("Ada"), [{ "number" => "A-1", "rep" => "Rae" }])

# Subqueries.
sql = queries { check("a subquery does not repeat a row", LIST.customers_in("EU"), ["Ada"]) }
check("a subquery is one query without a join", [sql.length, sql.first.include?("JOIN")], [1, false])
check("a subquery value is not SQL", LIST.customers_in(INJECTION), [])
check("a subquery on a scope", [LIST.open_for(false), LIST.open_for(true)], [1, 1])

# Nullable columns, unscope, strict loading, and locking.
check("comparisons of nullable columns", LIST.paid_since(Time.utc(2026, 1, 1)), ["A-2"])
check("unscope removes a limit", LIST.page_and_total, [1, 2])
raises("strict loading refuses a lazy read", ActiveRecord::StrictLoadingViolationError, "customer") { LIST.lazy_customer }
check("or and and of comparisons", LIST.review(60, 80, "eu"), %w[A-2 B-1])
check("a value in an or is not SQL", LIST.review(60, 80, INJECTION), %w[B-1])
check("except and only", LIST.without_page, [2, 2])
first, second = Invoice.find(ada.id), Invoice.find(ada.id)
check("the first writer saves", LIST.rename(first, "A-1b"), "saved")
check("the second writer has a stale row", LIST.rename(second, "A-1c"), "stale update")
check("the stale write changed nothing", Invoice.find(ada.id).number, "A-1b")

# Totals. A count and a sum are Integer or Float also when no row matches.
# The databases do not put a null sum at the same place in an order.
check("customers by revenue", REVENUE.by_customer.reject { |row| row["invoices"].zero? }.map { |row| row["customer"] }, %w[Ada Bob])
check("a customer without an invoice", REVENUE.by_customer.sort_by { |row| row["customer"] }, [
  { "customer" => "Ada", "invoices" => 2, "revenue" => 1501, "average" => 750.5, "largest" => 1000, "latest" => day("2026-02-05") },
  { "customer" => "Bob", "invoices" => 1, "revenue" => 70, "average" => 70.0, "largest" => 70, "latest" => day("2026-02-05") },
  { "customer" => "Cy", "invoices" => 0, "revenue" => 0, "average" => nil, "largest" => nil, "latest" => nil }
])
check("the Ruby types of a joined total", REVENUE.by_customer.find { |row| row["customer"] == "Ada" }.values_at("invoices", "revenue", "average", "latest").map(&:class), [Integer, Integer, Float, Date])
check("totals in one row", REVENUE.totals("EU"), {
  "invoices" => 2, "customers" => 1, "revenue" => 1501, "tax" => 0.75, "average" => 750.5, "first" => day("2026-01-05"), "lastPaid" => Time.utc(2026, 2, 6, 10)
})
check("totals of no rows", REVENUE.totals("nowhere"), {
  "invoices" => 0, "customers" => 0, "revenue" => 0, "tax" => 0.0, "average" => nil, "first" => nil, "lastPaid" => nil
})
check("totals are one query", queries { REVENUE.totals("EU") }.length, 1)
check("a total value is not SQL", REVENUE.totals(INJECTION)["invoices"], 0)
check("one aggregate", REVENUE.newest_invoice, { "day" => day("2026-02-05") })

# A decimal is not a Haxe number: `Std.string` of it is "0.7505e3". SQLite gives no decimal
# here, so this relation gives the values of `pluck` as PostgreSQL does.
decimal_rows = begin
  ActiveRecord::Relation.class_eval do
    alias_method :plain_pluck, :pluck
    define_method(:pluck) { |*columns| plain_pluck(*columns).map { |row| row.map { |value| BigDecimal(value.to_s) } } }
  end
  REVENUE.by_customer_id
ensure
  ActiveRecord::Relation.class_eval { alias_method :pluck, :plain_pluck }
end
check("the totals of a decimal database", decimal_rows, [{ "revenue" => 1501, "average" => 750.5 }, { "revenue" => 70, "average" => 70.0 }])
check("their Ruby types", decimal_rows.first.values.map(&:class), [Integer, Float])
check("the average of an Int column is a Float", [REVENUE.average_cents("EU"), REVENUE.average_cents("EU").class], [750.5, Float])
check("the average of no rows is null", REVENUE.average_cents("nowhere"), nil)

# Group keys.
check("a Bool group key", REVENUE.by_dispute, [{ "disputed" => false, "invoices" => 2 }, { "disputed" => true, "invoices" => 1 }])
check("a date group key", REVENUE.by_day, [{ "day" => day("2026-01-05"), "tax" => 0.25 }, { "day" => day("2026-02-05"), "tax" => 0.5 }])
# The databases do not put null at the same place in an order.
check("a null group key", REVENUE.by_region.sort_by { |row| row["region"].to_s }, [{ "region" => nil, "invoices" => 1 }, { "region" => "EU", "invoices" => 2 }])
check("a joined and an own group key", REVENUE.by_customer_and_status, [
  { "customer" => "Ada", "status" => "paid", "revenue" => 501 },
  { "customer" => "Ada", "status" => "sent", "revenue" => 1000 },
  { "customer" => "Bob", "status" => "draft", "revenue" => 70 }
])
status = REVENUE.count_by_status
check("a map with an enum key", %w[draft sent paid].map { |key| status.get(key) }, [1, 1, 1])
customers = REVENUE.count_by_customer
check("a map with a joined key", [customers.get("Ada"), customers.get("Bob"), customers.get("Cy")], [2, 1, nil])
check("a Float sum", REVENUE.tax_total("EU"), 2.0)
check("a Float average", REVENUE.average_tax.to_f.round(4), 0.4167)

# What the compiler rejects fails in Rails.
raises("a filter without its join", ActiveRecord::StatementInvalid, "customer") { Invoice.where(customer: { name: "Ada" }).count }
raises("an order without its join", ActiveRecord::StatementInvalid, "customer") { Invoice.order(customer: { name: :asc }).to_a }
raises("a joined column without its join", ActiveRecord::StatementInvalid, "customer") { Invoice.pluck(customer: :name) }
raises("an aggregate over a table with an alias", ActiveRecord::StatementInvalid, "customers") do
  Invoice.joins(:customer).where(customer: { archived: false }).pick(Customer.arel_table[:id].maximum)
end
