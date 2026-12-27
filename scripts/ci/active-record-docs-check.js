#!/usr/bin/env node

// The query guide and the README of the ActiveRecord example name each typed query
// form. A form that disappears from the text fails here.
//
// The Ruby for these forms is the snapshot test/snapshots/m1/active_record_model.
// The code that must not compile is in test/fixtures/negative/rails_queries and
// test/fixtures/negative/rails_models.

const { readFileSync } = require("node:fs");
const { join, resolve } = require("node:path");

const root = resolve(__dirname, "..", "..");

const documents = [
  {
    file: "docs/railshx-query-guide.md",
    has: [
      "RailsHx Typed ActiveRecord Query Guide",
      "Todo.where({",
      "whereNot({status",
      "whereIn(Todo.f.status",
      "whereNotIn(Todo.f.status",
      "whereBetween(Todo.f.id",
      "whereNotBetween(Todo.f.id",
      "whereGt(Todo.f.id",
      "whereNotLte(Todo.f.id",
      "whereNull(Todo.f.notes",
      "whereNotNull(Todo.f.notes",
      "rewhere({status",
      "Todo.f.title.asc()",
      "Todo.a.user",
      "Association.nested(",
      ".preload(",
      ".eagerLoad(",
      "where({user:",
      "Todo.where.not(status:",
      "Todo.where(status: [",
      "Todo.where(id: 1..10)",
      "Todo.where(Todo.arel_table[:id].gt(1))",
      "Todo.f.title.lower().eq(\"ship\")",
      "Todo.where(Todo.f.id.gt(1))",
      "Todo.f.id.count().gt(1)",
      "whereSql(Sql.unsafeWhere",
      "orderSql(Sql.unsafeOrder",
      "Todo.where(notes: nil)",
      "var allOpen = Todo.all()",
      "Todo.distinct()",
      "Todo.none()",
      "Todo.reverseOrder()",
      "Todo.readOnly()",
      "Todo.lock()",
      "Lock.forUpdate()",
      "Todo.transaction(function()",
      "TransactionIsolation.serializable()",
      "@:railsScope",
      "@:railsDefaultScope",
      "scope :with_status",
      ".or(Todo.where({status",
      ".merge(Todo.where({completed",
      "select(Todo.f.title)",
      "reorder(Todo.f.id.desc())",
      "findBy({externalId",
      ".find(1)",
      "exists({externalId",
      ".count()",
      ".last()",
      "pluck(Todo.f.title)",
      "Projection.pluck(",
      "Projection.group(",
      "Group.count(",
      "Group.countHaving(",
      "minimum(Todo.f.id)",
      ".offset(",
      ".toArray()",
      "Todo.incomplete().includes(:user).order(title: :asc).offset(20).limit(10).to_a()",
    ],
    // The constant is `Todo` in the default Rails layout. Only the legacy single-root layout keeps the package.
    hasNot: ["Models::"],
  },
  {
    file: "examples/active_record_model/README.md",
    has: [
      "ActiveRecord Model And Query Example",
      "npm run test:active-record-model",
      "Todo.associations.user",
      "Association.nested(Todo.a.user, User.a.todos)",
      "where({user: {name:",
      "Todo.whereNot({status",
      "Todo.whereIn(Todo.f.status",
      "Todo.whereNotIn(Todo.f.status",
      "Todo.whereBetween(Todo.f.id",
      "Todo.whereNotBetween(Todo.f.id",
      "Todo.whereGt(Todo.f.id",
      "Todo.whereNotLte(Todo.f.id",
      "Todo.where(Todo.f.title.lower().eq(\"ship\"))",
      "Todo.f.id.count().gt(1)",
      "Todo.whereNull(Todo.f.notes",
      "Todo.whereNotNull(Todo.f.notes",
      "Todo.rewhere({completed: true})",
      "Todo.where.not(status:",
      "whereNull(Todo.f.notes)",
      "var allOpen = Todo",
      ".distinct()",
      "Todo.none()",
      "Todo.reverseOrder()",
      "Todo.readOnly()",
      "Todo.lock()",
      "Lock.forUpdate()",
      "Todo.transaction(function()",
      "TransactionIsolation.serializable()",
      ".or(Todo.where({status",
      ".merge(Todo.where({completed",
      "Todo.select(Todo.f.title)",
      "Todo.reorder(Todo.f.title.desc())",
      "Order.many([Todo.f.title.asc(), Todo.f.id.desc()])",
      "Todo.incomplete().includes(Todo.a.user)",
      "Todo.withStatus(\"open\")",
      "@:railsScope",
      "@:railsDefaultScope",
      "AuditLog.where({eventCount: 1})",
      "Todo.where({status: \"open\"}).offset(20).limit(10)",
      "Todo.exists({externalId",
      "assigned.find(1)",
      "Todo.count()",
      "Todo.last()",
      "Todo.pluck(Todo.f.title)",
      "Projection.pluck(Todo.where",
      "Projection.group(Todo.where",
      "Group.count(Todo.where",
      "Group.countHaving(Todo.where",
      "Todo.minimum(Todo.f.id)",
      "Todo.includes(User.a.todos)",
    ],
    hasNot: [],
  },
];

const problems = documents.flatMap(({ file, has, hasNot }) => {
  const text = readFileSync(join(root, file), "utf8");
  return [
    ...has.filter((expected) => !text.includes(expected)).map((expected) => `${file} is missing: ${expected}`),
    ...hasNot.filter((forbidden) => text.includes(forbidden)).map((forbidden) => `${file} must not have: ${forbidden}`),
  ];
});
if (problems.length > 0) {
  console.error(problems.join("\n"));
  process.exit(1);
}
console.log("[active-record-docs] OK");
