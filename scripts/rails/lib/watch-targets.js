"use strict";

/**
 * Which build targets of the repository todoapp watcher an edit burst affects.
 *
 * Why: the todoapp has two Haxe targets, the Ruby server (`Main`, compiled
 * through the managed compile server) and the Genes client
 * (`client.TodoClient`). Both read `examples/todoapp_rails/src`, so a
 * classpath rule cannot tell them apart. Each compile of the watcher therefore
 * asks Haxe for the files it read (`-D dump-dependencies`), and an edit
 * rebuilds only the targets that read the edited file.
 *
 * The rule, for each target:
 * - An added file rebuilds every target that watches its directory: a new
 *   module can be found by `--macro include(...)`, or can hide another one.
 * - A changed or removed file that is not a `.hx` module rebuilds every target
 *   that watches it: a macro can read an `.hxml`, `.json` or template file
 *   without Haxe recording it.
 * - A changed or removed `.hx` file rebuilds the targets whose dependency set
 *   holds it.
 * - A target with no dependency set (no dump yet, or its last compile failed)
 *   rebuilds for every change it watches, as the watcher did before.
 * - A served target also rebuilds for every `.hx` file outside its
 *   `trustedRoot` (the app's own sources). A warm server compile lists only
 *   the macro modules that it ran, so its dump can miss a macro module of the
 *   compiler or a library; the compile server restarts for those files anyway.
 *
 * The dependency set of a target is the union of the dumps of its compiles in
 * one watcher session, so a warm dump never makes it smaller. The dump
 * directory holds the session id, so a dump of another session is never read.
 * `lib/hxruby/development_watcher.rb` applies the same rule to the packaged
 * `hxruby:watch` tasks.
 */

const { existsSync, mkdirSync, readdirSync, readFileSync, writeFileSync } = require("node:fs");
const { dirname, join, resolve, sep } = require("node:path");

/** The Haxe arguments that make a compile write its dependency dump into `dir`. */
function dependencyDumpArgs(dir) {
  return ["-D", "dump-dependencies", "-D", `dump_path=${dir}`];
}

/**
 * Reads the dependency dump that `dependencyDumpArgs(dir)` made Haxe write:
 * `<dir>/<context>/dependencies.dump` for the target platform and for the
 * `macro` context. Each module line is `<file>:` and each dependency line is
 * `\t<file>`; both name files the compile read. Returns a Set of absolute
 * paths, or null when the directory holds no dump.
 */
function readDependencyDump(dir, cwd = process.cwd()) {
  if (!existsSync(dir)) {
    return null;
  }
  const files = new Set();
  let found = false;
  for (const context of readdirSync(dir)) {
    const dump = join(dir, context, "dependencies.dump");
    if (!existsSync(dump)) {
      continue;
    }
    found = true;
    for (const line of readFileSync(dump, "utf8").split("\n")) {
      const file = line.startsWith("\t") ? line.slice(1) : line.replace(/:$/, "");
      if (file.trim() !== "") {
        files.add(resolve(cwd, file));
      }
    }
  }
  return found ? files : null;
}

function inside(path, directory) {
  return path === directory || path.startsWith(directory.endsWith(sep) ? directory : directory + sep);
}

/**
 * The reason that `target` must rebuild for `changes`, or null.
 *
 * `changes` is `{ added, changed, removed }`, each a list of absolute paths.
 * `target` is `{ name, roots, dependencies, trustedRoot }`: `roots` lists the
 * files and directories whose files the target can read, `dependencies` is a
 * Set of absolute paths or null, and `trustedRoot` is set for a served target.
 */
function rebuildReason(changes, target) {
  const watched = (path) => target.roots.some((root) => inside(path, root));
  for (const path of changes.added) {
    if (watched(path)) {
      return `${path} was added`;
    }
  }
  for (const path of [...changes.changed, ...changes.removed]) {
    if (!watched(path)) {
      continue;
    }
    if (!path.endsWith(".hx")) {
      return `${path} is not a Haxe module`;
    }
    if (!target.dependencies) {
      return `the ${target.name} target has no dependency list`;
    }
    if (target.dependencies.has(path)) {
      return `the ${target.name} target read ${path}`;
    }
    if (target.trustedRoot && !inside(path, target.trustedRoot)) {
      return `${path} is outside the app sources`;
    }
  }
  return null;
}

/** The names of the targets that must rebuild for `changes`, in target order. */
function affectedTargets(changes, targets) {
  return targets.filter((target) => rebuildReason(changes, target) !== null).map((target) => target.name);
}

/**
 * Compares two snapshots (Maps of absolute path to a stat signature) and
 * returns `{ added, changed, removed }`.
 */
function diffSnapshots(before, after) {
  const changes = { added: [], changed: [], removed: [] };
  for (const [path, signature] of after) {
    if (!before.has(path)) {
      changes.added.push(path);
    } else if (before.get(path) !== signature) {
      changes.changed.push(path);
    }
  }
  for (const path of before.keys()) {
    if (!after.has(path)) {
      changes.removed.push(path);
    }
  }
  return changes;
}

/**
 * Saves a snapshot for the watcher that starts after another command built the
 * targets. Take it before the builds, so that the watcher finds every edit
 * since then. A failed write is not an error: `readBaseline` then finds no
 * usable file and the watcher builds again.
 */
function saveBaseline(path, snapshot) {
  try {
    mkdirSync(dirname(path), { recursive: true });
    writeFileSync(path, JSON.stringify([...snapshot]));
  } catch (error) {
    console.error(`[todoapp] Could not save the source snapshot: ${error.message}`);
  }
}

/** The snapshot that `saveBaseline` wrote, or null when it is missing or damaged. */
function readBaseline(path) {
  try {
    return new Map(JSON.parse(readFileSync(path, "utf8")));
  } catch {
    return null;
  }
}

module.exports = { affectedTargets, dependencyDumpArgs, diffSnapshots, inside, readBaseline, readDependencyDump, rebuildReason, saveBaseline };
