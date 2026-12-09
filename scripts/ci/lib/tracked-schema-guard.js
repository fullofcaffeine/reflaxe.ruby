const { existsSync, readFileSync } = require("node:fs");
const { join } = require("node:path");

// Guard for a lane that runs Rails database tasks inside a tracked generated
// app (the todoapp under `examples/todoapp_rails/build/rails`).
//
// Why: `db:migrate` and `db:prepare` dump `db/schema.rb` after they run, and
// the dumper writes columns in the order that the database holds them. A lane
// must leave the tracked file byte-identical. Otherwise each run leaves a
// modified file in the work tree (bead haxe_ruby-z3lb.18: the tracked file was
// in the alphabetical order of Rails 8.1.0 to 8.1.3, and the lanes wrote
// migration order).
//
// How: read the file before the Rails stages and compare after them. The
// check does not use git, so it also works on staged or uncommitted work, and
// it costs two file reads.
//
// A difference has two possible causes:
//   1. A migration changed and `db/schema.rb` was not regenerated. The file
//      that the lane wrote is the new correct one: review and commit it.
//   2. The lane is not deterministic, for example it dumped from a database
//      that an older run left behind. Fix the lane.
function captureTrackedSchema(appDir) {
  const path = join(appDir, "db", "schema.rb");
  return { path, before: existsSync(path) ? readFileSync(path, "utf8") : null };
}

// Returns null when the file is unchanged, or a message that explains the
// difference. The caller decides how to fail.
function trackedSchemaChange(label, snapshot) {
  const after = existsSync(snapshot.path) ? readFileSync(snapshot.path, "utf8") : null;
  if (after === snapshot.before) {
    return null;
  }
  return [
    `[${label}] the Rails database tasks rewrote the tracked ${snapshot.path}.`,
    `[${label}] If a migration changed, the new file is correct: review it with \`git diff\` and commit it.`,
    `[${label}] If no migration changed, the lane dumped a database with a different column order.`,
    `[${label}] Delete the local db/*.sqlite3 files of the app, restore the file, and run the lane again.`,
  ].join("\n");
}

function requireTrackedSchemaUnchanged(label, snapshot) {
  const message = trackedSchemaChange(label, snapshot);
  if (message !== null) {
    console.error(message);
    process.exit(1);
  }
  console.log(`[${label}] The tracked db/schema.rb is unchanged.`);
}

module.exports = { captureTrackedSchema, requireTrackedSchemaUnchanged, trackedSchemaChange };
