#!/usr/bin/env node

const { chmodSync, existsSync, mkdtempSync, mkdirSync, readFileSync, rmSync, statSync, writeFileSync } = require("node:fs");
const { delimiter, join, resolve } = require("node:path");
const { spawnSync } = require("node:child_process");
const { createHash } = require("node:crypto");
const { tmpdir } = require("node:os");
const { sha256File, verifyArtifactManifest } = require("../release/artifact-utils");

const root = resolve(__dirname, "..", "..");
const supportMatrix = JSON.parse(readFileSync(join(root, "lib", "hxruby", "support_matrix.json"), "utf8"));
const parserVersion = supportMatrix.migrationParser.version;
const stagedVersion = "0.2.3";
const stagedTag = `v${stagedVersion}`;
const sourceSha = run("git", ["rev-parse", "HEAD"]).stdout.trim();
const gemName = "hxruby-release.gem";
const gemPath = join(root, "dist", gemName);
const sidecarPath = `${gemPath}.sha256.json`;

function fail(message) {
  console.error(`[gem-package] ERROR: ${message}`);
  process.exit(1);
}

function run(command, args, options = {}) {
  const result = spawnSync(command, args, {
    cwd: options.cwd ?? root,
    env: options.env ?? process.env,
    encoding: "utf8",
    stdio: ["ignore", "pipe", "pipe"],
  });
  if (result.status !== 0 && !options.allowFailure) {
    process.stdout.write(result.stdout);
    process.stderr.write(result.stderr);
    process.exit(result.status ?? 1);
  }
  return result;
}

// Consumer fixtures live outside the repo's .ruby-version ancestry, so retain
// the selected interpreter instead of letting an rbenv shim choose system Ruby.
const activeRuby = run("ruby", ["-rrbconfig", "-e", "print RbConfig.ruby"]).stdout.trim();
const activeRake = run(activeRuby, [
  "-rrubygems",
  "-e",
  'print Gem.bin_path("rake", "rake")',
]).stdout.trim();
const activeRubyVersion = run(activeRuby, ["-e", "print RUBY_VERSION"]).stdout.trim();

function rubySupportsGemInstallCheck() {
  const current = activeRubyVersion.split(".").slice(0, 2).map(Number);
  const minimum = supportMatrix.ruby.minimumVersion.split(".").map(Number);
  return current[0] > minimum[0] || (current[0] === minimum[0] && current[1] >= minimum[1]);
}

const trackedDiffBefore = `${run("git", ["diff", "--binary"]).stdout}${run("git", ["diff", "--cached", "--binary"]).stdout}`;

run("node", ["scripts/release/build-gem-package.js", stagedVersion, stagedTag, sourceSha]);

const sidecar = JSON.parse(readFileSync(sidecarPath, "utf8"));
if (
  sidecar.localFilename !== gemName ||
  sidecar.hostedFilename !== `hxruby-${stagedVersion}.gem` ||
  sidecar.bytes !== statSync(gemPath).size ||
  sidecar.sha256 !== sha256File(gemPath) ||
  sidecar.version !== stagedVersion ||
  sidecar.gitTag !== stagedTag ||
  sidecar.sourceSha !== sourceSha
) {
  fail("gem artifact SHA-256 sidecar does not match the exact built gem and release identity");
}

const tempRoot = mkdtempSync(join(tmpdir(), "hxruby-gem."));
try {
  run("gem", ["unpack", gemPath, "--target", tempRoot]);
  // RubyGems names the unpack directory from the fixed local artifact path;
  // the gem specification and installed identity still carry stagedVersion.
  const unpackedRoot = join(tempRoot, "hxruby-release");
  verifyArtifactManifest(unpackedRoot, "hxruby-gem");

  for (const required of [
    "haxelib.json",
    "artifact-manifest.json",
    "release-provenance.json",
    "hxruby.gemspec",
    "lib/hxruby.rb",
    "lib/hxruby/support_matrix.json",
    "lib/hxruby/support_matrix.rb",
    "lib/hxruby/stdlib_coverage.json",
    "lib/hxruby/rbs.rb",
    "lib/hxruby/rbs/source_parser.rb",
    "lib/hxruby/rbs/haxe_extern_renderer.rb",
    "lib/hxruby/rbs/extern_generator.rb",
    "lib/hxruby/rbs/cli.rb",
    "lib/hxruby/compile_server.rb",
    "lib/hxruby/development_watcher.rb",
    "lib/hxruby/haxe_libraries.rb",
    "lib/hxruby/importmap_imports.rb",
    "lib/hxruby/diagnostic_hints.rb",
    "lib/hxruby/diagnostic_codes.json",
    "lib/hxruby/diagnostic_codes.rb",
    "lib/hxruby/diagnostics.rb",
    "lib/hxruby/error_positions.rb",
    "lib/hxruby/locale_files.rb",
    "lib/hxruby/model_contracts.rb",
    "lib/hxruby/source_map.rb",
    "lib/hxruby/trace.rb",
    "lib/hxruby/generators/translations.rb",
    "lib/hxruby/generators/migration_parser.rb",
    "lib/hxruby/generators/migration_parser_profile.rb",
    "lib/hxruby/generators/migration_source_reader.rb",
    "lib/hxruby/tasks.rb",
    "lib/generators/hxruby/adopt/adopt_generator.rb",
    "lib/generators/hxruby/install/install_generator.rb",
    "lib/generators/hxruby/routes/routes_generator.rb",
    "lib/generators/hxruby/translations/translations_generator.rb",
    "lib/generators/hxruby/controller/controller_generator.rb",
    "lib/generators/hxruby/mailer/mailer_generator.rb",
    "lib/generators/hxruby/template/template_generator.rb",
    "lib/generators/hxruby/test/test_generator.rb",
    "lib/generators/hxruby/scaffold/scaffold_generator.rb",
    "LICENSE",
    "LICENSE-OUTPUT.md",
    "THIRD_PARTY_NOTICES.md",
    "runtime/hxruby/core.rb",
    "runtime/hxruby/data_define.rb",
    "runtime/hxruby/hx_exception.rb",
    "runtime/hxruby/source_map.rb",
    "vendor/genes/src/genes/Generator.hx",
    "vendor/genes/haxelib.json",
    "scripts/rails/adopt.rb",
    "scripts/rails/app.rb",
    "scripts/rails/controller.rb",
    "scripts/rails/mailer.rb",
    "scripts/rails/template.rb",
    "scripts/rails/test.rb",
    "scripts/rails/generate-routes.rb",
    "scripts/rails/scaffold.rb",
    "scripts/rbs/generate-extern.rb",
    "std/ruby/CSV.hx",
    "std/ruby/CSVGenerateOptions.hx",
    "std/ruby/CSVParseOptions.hx",
    "std/ruby/CSVRow.hx",
    "std/ruby/Date.hx",
    "std/ruby/MatchData.hx",
    "std/ruby/MatchOffset.hx",
    "std/ruby/Open3.hx",
    "std/ruby/Open3Capture.hx",
    "std/ruby/Open3Executable.hx",
    "std/ruby/Open3Status.hx",
    "std/ruby/Regexp.hx",
    "std/ruby/RegexpCompileOptions.hx",
    "std/ruby/RegexpOptions.hx",
    "std/ruby/Set.hx",
    "std/ruby/Time.hx",
    "std/ruby/TimeParsing.hx",
    "std/ruby/URI.hx",
    "std/ruby/URIValue.hx",
    "std/rails/action_cable/ChannelRef.hx",
    "std/rails/action_cable/Consumer.hx",
    "std/rails/active_support/RailsTime.hx",
    "std/rails/active_support/TimeWithZone.hx",
    "std/rails/active_support/TimeZone.hx",
    "std/reflaxe/js/Async.hx",
    "std/reflaxe/js/GenesServerPolicy.hx",
    "std/rails/turbo/StreamName.hx",
    "std/rails/turbo/StreamTarget.hx",
    "std/rails/turbo/Turbo.hx",
    "std/rails/turbo/TurboStreams.hx",
    "std/rails/turbo/TurboVisitAction.hx",
    "std/rails/macros/ChannelMacro.hx",
  ]) {
    if (!existsSync(join(unpackedRoot, required))) {
      fail(`gem missing required entry: ${required}`);
    }
  }
  const provenance = JSON.parse(readFileSync(join(unpackedRoot, "release-provenance.json"), "utf8"));
  if (provenance.version !== stagedVersion || provenance.gitTag !== stagedTag || provenance.sourceSha !== sourceSha) {
    fail("gem release identity does not match staged version/tag/source SHA");
  }

  const packagedDependencies = JSON.parse(run(activeRuby, [
    "-rjson",
    "-rrubygems/package",
    "-e",
    "spec = Gem::Package.new(ARGV.fetch(0)).spec; print JSON.generate(spec.runtime_dependencies.map { |dependency| [dependency.name, dependency.requirement.to_s] })",
    gemPath,
  ]).stdout);
  // The gem must stay installable beside any prism version. Migration adoption
  // owns the exact parser pin and checks it when the parser runs.
  if (JSON.stringify(packagedDependencies) !== "[]") {
    fail(`gem must declare no runtime dependencies: ${JSON.stringify(packagedDependencies)}`);
  }

  const runtimeCheck = [
    "require 'hxruby'",
    `abort 'version mismatch' unless HXRuby::VERSION == ${JSON.stringify(stagedVersion)}`,
    "abort 'stringify mismatch' unless HXRuby.stringify([1, 2]) == '[1,2]'",
    "raise HxException.wrap({ 'message' => 'boom' }) rescue (ex = $!)",
    "abort 'exception mismatch' unless ex.message == '{message: boom}'",
    "abort 'plain packaged hxruby load eagerly loaded Prism' if Object.const_defined?(:Prism)",
  ].join("; ");
  run(activeRuby, ["-I", join(unpackedRoot, "lib"), "-e", runtimeCheck]);

  const tasksCheck = [
    "require 'rake'",
    "require 'hxruby/tasks'",
    "expected = %w[hxruby:compile hxruby:compile:client hxruby:db:migrate hxruby:db:prepare hxruby:db:rollback hxruby:rails hxruby:start hxruby:start:watch hxruby:dev hxruby:test hxruby:routes hxruby:translations hxruby:models hxruby:doctor hxruby:check hxruby:clean hxruby:production hxruby:watch hxruby:watch:all hxruby:watch:client hxruby:gen:adopt hxruby:gen:app hxruby:gen:controller hxruby:gen:mailer hxruby:gen:template hxruby:gen:test hxruby:gen:model hxruby:gen:routes hxruby:gen:translations]",
    "names = Rake::Task.tasks.map(&:name)",
    "missing = expected - names",
    "abort \"missing tasks: #{missing.join(', ')}\" unless missing.empty?",
  ].join("; ");
  run(activeRuby, ["-I", join(unpackedRoot, "lib"), "-e", tasksCheck]);
  smokeMigrationParser(unpackedRoot);
  smokeRbsGenerator(unpackedRoot);
  smokeDoctorTask(unpackedRoot);
  smokeDoctorFailureTask(unpackedRoot);
  smokeClientLibrary(unpackedRoot);
  smokeCheckTask(unpackedRoot);
  smokeCleanTask(unpackedRoot);
  smokeProductionTask(unpackedRoot);

  if (rubySupportsGemInstallCheck()) {
    const gemHome = join(tempRoot, "gems");
    const gemBin = join(tempRoot, "bin");
    const installEnv = {
      ...process.env,
      GEM_HOME: gemHome,
      GEM_PATH: gemHome,
      PATH: `${gemBin}:${process.env.PATH}`,
    };
    // This is the consumer proof that the artifact installs with no other gem.
    // --local forbids a dependency fetch, so a reintroduced runtime dependency
    // fails here.
    run("gem", ["install", gemPath, "--local", "--install-dir", gemHome, "--bindir", gemBin, "--no-document"], {
      env: installEnv,
    });

    const installCheck = [
      "require 'rubygems'",
      `gem 'hxruby', ${JSON.stringify(stagedVersion)}`,
      "require 'hxruby'",
      `abort 'installed version mismatch' unless HXRuby::VERSION == ${JSON.stringify(stagedVersion)}`,
      "abort 'installed stringify mismatch' unless HXRuby.stringify({ 'a' => 1 }) == '{a: 1}'",
      "abort 'plain hxruby load eagerly loaded Prism' if Object.const_defined?(:Prism)",
      "installed = Dir.children(File.join(Gem.dir, 'specifications')).select { |entry| entry.end_with?('.gemspec') }.sort",
      `abort "hxruby installed other gems: #{installed.join(', ')}" unless installed == [${JSON.stringify(`hxruby-${stagedVersion}.gemspec`)}]`,
    ].join("; ");
    run(activeRuby, ["-e", installCheck], {
      env: installEnv,
    });
    smokeInstalledMigrationParserWithoutPrism(activeRuby, installEnv);

    const rubyDefaultGemPath = run(activeRuby, ["-rrubygems", "-e", "print Gem.path.join(File::PATH_SEPARATOR)"]).stdout.trim();
    const installedTasksEnv = {
      ...installEnv,
      GEM_PATH: [gemHome, rubyDefaultGemPath].filter(Boolean).join(delimiter),
    };
    const installedTasksCheck = [
      "require 'rubygems'",
      `gem 'hxruby', ${JSON.stringify(stagedVersion)}`,
      "require 'hxruby/tasks'",
      "expected = %w[hxruby:compile hxruby:compile:client hxruby:db:migrate hxruby:db:prepare hxruby:db:rollback hxruby:rails hxruby:start hxruby:start:watch hxruby:dev hxruby:test hxruby:routes hxruby:translations hxruby:models hxruby:doctor hxruby:check hxruby:clean hxruby:production hxruby:watch hxruby:watch:all hxruby:watch:client hxruby:gen:adopt hxruby:gen:app hxruby:gen:controller hxruby:gen:mailer hxruby:gen:template hxruby:gen:test hxruby:gen:model hxruby:gen:routes hxruby:gen:translations]",
      "names = Rake::Task.tasks.map(&:name)",
      "missing = expected - names",
      "abort \"installed gem missing tasks: #{missing.join(', ')}\" unless missing.empty?",
    ].join("; ");
    run(activeRuby, ["-e", installedTasksCheck], {
      env: installedTasksEnv,
    });
    // The application supplies the exact parser gem. The Ruby default gem
    // path, which CI fills with that version, stands in for it here.
    smokeInstalledMigrationParser(activeRuby, installedTasksEnv);
  } else {
    process.stdout.write(`[gem-package] Skipped gem install smoke on unsupported local Ruby ${activeRubyVersion}\n`);
  }
} finally {
  rmSync(tempRoot, { force: true, recursive: true });
}

function smokeRbsGenerator(unpackedRoot) {
  const fixtureRoot = join(tempRoot, "rbs-generator-smoke");
  mkdirSync(fixtureRoot, { recursive: true });
  writeFileSync(join(fixtureRoot, "catalog.rbs"), "class PackagedCatalog\n  def label: (String value) -> String\nend\n");
  const result = run(activeRuby, [
    "-I",
    join(unpackedRoot, "lib"),
    join(unpackedRoot, "scripts", "rbs", "generate-extern.rb"),
    "--root",
    fixtureRoot,
    "--input",
    "catalog.rbs",
    "--constant",
    "PackagedCatalog",
    "--package",
    "packaged.rbs",
  ]);
  if (!result.stdout.includes("extern class PackagedCatalog") || !result.stdout.includes("public function label(value:String):String;")) {
    fail("packaged gem RBS generator mismatch");
  }
}

function smokeMigrationParser(unpackedRoot) {
  run(activeRuby, ["-I", join(unpackedRoot, "lib"), "-e", migrationParserSmokeScript()]);
}

function smokeInstalledMigrationParser(ruby, env) {
  const script = [
    "require 'rubygems'",
    `gem 'hxruby', ${JSON.stringify(stagedVersion)}`,
    migrationParserSmokeScript(),
  ].join("; ");
  run(ruby, ["-e", script], { env });
}

// With only hxruby installed, the parser must fail closed and name the Gemfile
// line. A Ruby that ships the exact parser version as a default gem can still
// activate it, so on that Ruby the parse must succeed instead.
function smokeInstalledMigrationParserWithoutPrism(ruby, env) {
  const gemfileHint = `Add \`gem "prism", "${parserVersion}", group: :development\` to the application Gemfile`;
  const script = [
    "require 'rubygems'",
    `gem 'hxruby', ${JSON.stringify(stagedVersion)}`,
    `bundled = !Gem::Specification.find_all_by_name('prism', ${JSON.stringify(`= ${parserVersion}`)}).empty?`,
    "begin",
    `  ${migrationParserSmokeScript()}`,
    "  abort 'installed parser ran without the exact Prism gem' unless bundled",
    "rescue HXRuby::Generators::Error => error",
    "  abort \"unexpected parser failure: #{error.message}\" if bundled",
    "  abort \"parser failure is not actionable: #{error.message}\" unless error.message.include?('[parser_unavailable]')",
    `  abort "parser failure does not name the Gemfile line: #{error.message}" unless error.message.include?(${rubySingleQuoted(gemfileHint)})`,
    "  abort 'Prism was loaded after the parser failed' if Object.const_defined?(:Prism)",
    "end",
  ].join("\n");
  run(ruby, ["-e", script], { env });
}

function rubySingleQuoted(value) {
  return `'${value.replace(/\\/g, "\\\\").replace(/'/g, "\\'")}'`;
}

function migrationParserSmokeScript() {
  return [
    "require 'fileutils'",
    "require 'tmpdir'",
    "require 'hxruby/generators/migration_parser'",
    "require 'hxruby/generators/migration_source_reader'",
    "root = Dir.mktmpdir('hxruby-packaged-parser.')",
    "begin",
    "  relative = 'db/migrate/20260824000000_add_status_to_widgets.rb'",
    "  FileUtils.mkdir_p(File.join(root, 'db', 'migrate'))",
    "  File.write(File.join(root, relative), \"class AddStatusToWidgets < ActiveRecord::Migration[7.1]\\n  def change\\n    add_column :widgets, :status, :string\\n  end\\nend\\n\")",
    "  reader = HXRuby::Generators.const_get(:MigrationSourceReader, false).new(root)",
    "  parser = HXRuby::Generators.const_get(:MigrationParser, false)",
    "  candidate = parser.parse(reader.read(relative))",
    `  abort 'wrong Prism version' unless candidate.parser_version == ${JSON.stringify(parserVersion)}`,
    "  abort 'packaged parser candidate mismatch' unless candidate.class_name == 'AddStatusToWidgets' && candidate.operations.length == 1",
    "ensure",
    "  FileUtils.rm_rf(root)",
    "end",
  ].join("; ");
}

const trackedDiffAfter = `${run("git", ["diff", "--binary"]).stdout}${run("git", ["diff", "--cached", "--binary"]).stdout}`;
if (trackedDiffAfter !== trackedDiffBefore) fail("gem staging changed tracked checkout files");

console.log(`[gem-package] OK: ${gemName}`);

function smokeDoctorTask(unpackedRoot) {
  const appRoot = join(tempRoot, "doctor-smoke-app");
  const fakeBin = join(appRoot, "fake-bin");
  mkdirSync(fakeBin, { recursive: true });
  mkdirSync(join(appRoot, ".railshx"), { recursive: true });
  mkdirSync(join(appRoot, "generated"), { recursive: true });
  writeFileSync(join(appRoot, "build.hxml"), "-D ruby_output=generated\n# fake server build\n");
  writeFileSync(join(appRoot, "build-client.hxml"), "# fake client build\n");
  const generatedPath = join(appRoot, "generated", "owned.rb");
  writeFileSync(generatedPath, "# Generated by RailsHx.\nclass Owned; end\n");
  writeFileSync(join(appRoot, ".railshx", "manifest.json"), `${JSON.stringify({
    version: 1,
    outputs: [{
      output: "generated/owned.rb",
      kind: "ruby",
      source: "hxruby:generator",
      sha256: sha256File(generatedPath),
    }],
  })}\n`);
  writeExecutable(join(fakeBin, "haxe"), [
    "#!/usr/bin/env ruby",
    'puts "4.3.7"',
  ]);
  writeExecutable(join(fakeBin, "node"), [
    "#!/usr/bin/env ruby",
    'puts "v22.14.0"',
  ]);
  writeFileSync(join(appRoot, "Rakefile"), 'require "hxruby/tasks"\n');

  const result = run(activeRuby, [activeRake, "hxruby:doctor"], {
    cwd: appRoot,
    env: {
      ...process.env,
      RUBYLIB: [join(unpackedRoot, "lib"), process.env.RUBYLIB].filter(Boolean).join(delimiter),
      PATH: [fakeBin, process.env.PATH].filter(Boolean).join(delimiter),
    },
  });
  const output = `${result.stdout}\n${result.stderr}`;
  for (const expected of [
    `[hxruby:doctor] INFO: hxruby ${stagedVersion}; Ruby`,
    "[hxruby:doctor] INFO: Haxe 4.3.7",
    "generated Ruby roots from build.hxml: generated",
    'generated ownership manifest .railshx/manifest.json version 1 tracks 1 outputs; generator sources ["hxruby:generator"]',
    "[hxruby:doctor] OK",
  ]) {
    if (!output.includes(expected)) {
      process.stdout.write(result.stdout);
      process.stderr.write(result.stderr);
      fail(`hxruby:doctor output is missing installed identity or provenance: ${expected}`);
    }
  }
}

function smokeDoctorFailureTask(unpackedRoot) {
  const appRoot = join(tempRoot, "doctor-failure-smoke-app");
  const fakeBin = join(appRoot, "fake-bin");
  mkdirSync(fakeBin, { recursive: true });
  mkdirSync(join(appRoot, "db", "migrate"), { recursive: true });
  writeFileSync(join(appRoot, "build.hxml"), "-D ruby_output=generated\n# fake server build\n");
  writeFileSync(join(appRoot, "build-client.hxml"), "# fake client build\n");
  writeFileSync(join(appRoot, "db", "migrate", "20260101000000_create_users.rb"), "class CreateUsers < ActiveRecord::Migration[7.1]\nend\n");
  writeFileSync(join(appRoot, "db", "migrate", "20260101000000_create_members.rb"), "class CreateUsers < ActiveRecord::Migration[7.1]\nend\n");
  writeExecutable(join(fakeBin, "haxe"), [
    "#!/usr/bin/env ruby",
    'puts "4.3.7"',
  ]);
  writeFileSync(join(appRoot, "Rakefile"), 'require "hxruby/tasks"\n');

  const result = run(activeRuby, [activeRake, "hxruby:doctor"], {
    cwd: appRoot,
    allowFailure: true,
    env: {
      ...process.env,
      RUBYLIB: [join(unpackedRoot, "lib"), process.env.RUBYLIB].filter(Boolean).join(delimiter),
      PATH: [fakeBin, process.env.PATH].filter(Boolean).join(delimiter),
    },
  });
  const output = `${result.stdout}\n${result.stderr}`;
  if (result.status === 0 || !output.includes("duplicate Rails migration timestamp") || !output.includes("duplicate Rails migration class")) {
    process.stdout.write(result.stdout);
    process.stderr.write(result.stderr);
    fail("hxruby:doctor did not fail on duplicate migration timestamp/class diagnostics");
  }
}

function smokeClientLibrary(unpackedRoot) {
  const appRoot = join(tempRoot, "client-library-smoke-app");
  const clientOut = join(appRoot, "client.js");
  const unexpectedRubyOut = join(appRoot, "unexpected-ruby-out");
  mkdirSync(join(appRoot, "src"), { recursive: true });
  mkdirSync(join(appRoot, "haxe_libraries"), { recursive: true });
  writeFileSync(join(appRoot, ".haxerc"), '{\n  "version": "4.3.7",\n  "resolveLibs": "scoped"\n}\n');
  writeFileSync(
    join(appRoot, "haxe_libraries", "railshx.client.hxml"),
    [
      `-cp ${join(unpackedRoot, "std")}`,
      `-D railshx.client=${stagedVersion}`,
      "",
    ].join("\n"),
  );
  writeFileSync(
    join(appRoot, "src", "ClientMain.hx"),
    [
      "import rails.action_cable.Channel;",
      "import rails.action_cable.Consumer;",
      "import rails.turbo.Turbo;",
      "import rails.turbo.TurboVisitAction;",
      "import reflaxe.js.Async;",
      "typedef PackagedChannelParams = { var roomId:String; }",
      "typedef PackagedChannelPayload = { var title:String; }",
      "class PackagedChannelBase<TParams, TPayload> extends Channel<TParams, TPayload> {}",
      "@:railsChannel",
      "class PackagedChannel extends PackagedChannelBase<PackagedChannelParams, PackagedChannelPayload> {",
      "\tpublic function subscribed():Void {}",
      "}",
      "class ClientMain {",
      "\tstatic function main():Void {",
      "\t\tTurbo.onLoad(function(_) {});",
      "\t\tTurbo.visit(\"/\", { action: TurboVisitAction.Replace });",
      "\t\tAsync.delay(1);",
      "\t\tPackagedChannel.client.subscribe(Consumer.create(), {roomId: \"main\"}, {",
      "\t\t\treceived: function(payload):Void { trace(payload.title); }",
      "\t\t});",
      "\t}",
      "}",
      "",
    ].join("\n"),
  );

  run("haxe", [
    "-cp",
    "src",
    "-lib",
    "railshx.client",
    "-main",
    "ClientMain",
    "-js",
    clientOut,
    "--dce=full",
  ], { cwd: appRoot });

  if (!existsSync(clientOut)) {
    fail("railshx.client gem smoke did not emit client.js");
  }
  const clientJs = readFileSync(clientOut, "utf8");
  if (!clientJs.includes('channel : "PackagedChannel"') || !clientJs.includes("payload.title")) {
    fail("railshx.client gem smoke did not preserve the packaged typed ActionCable channel contract");
  }
  if (clientJs.includes("ChannelRef") || clientJs.includes("PackagedChannel = function")) {
    fail("railshx.client gem smoke emitted a ChannelRef wrapper or server channel class");
  }
  if (existsSync(unexpectedRubyOut)) {
    fail("railshx.client gem smoke unexpectedly produced Ruby output");
  }
}

function smokeCheckTask(unpackedRoot) {
  const appRoot = join(tempRoot, "check-smoke-app");
  const fakeBin = join(appRoot, "fake-bin");
  const logPath = join(appRoot, "task.log");
  mkdirSync(fakeBin, { recursive: true });
  writeFileSync(join(appRoot, "build.hxml"), "-D ruby_output=generated\n# fake server build\n");
  writeExecutable(join(fakeBin, "haxe"), [
    "#!/usr/bin/env ruby",
    `File.open(ENV.fetch("HXRUBY_TASK_LOG"), "a") { |file| file.puts("haxe #{ARGV.join(' ')}") }`,
    `Dir.mkdir("generated") unless Dir.exist?("generated")`,
    `File.write("generated/ok.rb", "class GeneratedOk; end\\n")`,
  ]);
  writeFileSync(join(appRoot, "Rakefile"), 'require "hxruby/tasks"\n');

  const env = {
    ...process.env,
    HXRUBY_TASK_LOG: logPath,
    RUBYLIB: [join(unpackedRoot, "lib"), process.env.RUBYLIB].filter(Boolean).join(delimiter),
    PATH: [fakeBin, process.env.PATH].filter(Boolean).join(delimiter),
  };
  run(activeRuby, [activeRake, "hxruby:check"], { cwd: appRoot, env });

  const actual = readFileSync(logPath, "utf8");
  if (actual !== "haxe build.hxml\n") {
    fail(`hxruby:check task compile order mismatch:\n${actual}`);
  }

  // The documented loop is "edit the Haxe source, run hxruby:check". A
  // generator-written file that the user edited or deleted is not drift.
  const sha256Text = (text) => createHash("sha256").update(text).digest("hex");
  const scaffolds = [
    { output: "build.hxml", kind: "app_scaffold", source: "hxruby:install", sha256: sha256Text("# as generated\n") },
    { output: "src_haxe/Removed.hx", kind: "haxe_adopted_service", source: "hxruby:adopt", sha256: sha256Text("removed\n") },
  ];
  const compiled = (content) => ({ output: "generated/ok.rb", kind: "ruby_source", source: "reflaxe.ruby:compile", sha256: sha256Text(content) });
  const writeManifest = (outputs) => {
    mkdirSync(join(appRoot, ".railshx"), { recursive: true });
    writeFileSync(join(appRoot, ".railshx", "manifest.json"), JSON.stringify({ version: 1, outputs }, null, 2) + "\n");
  };

  writeManifest([...scaffolds, compiled("class GeneratedOk; end\n")]);
  const edited = run(activeRuby, [activeRake, "hxruby:check"], { cwd: appRoot, env });
  if (!edited.stdout.includes("[hxruby:check] INFO: 1 scaffolded file(s) edited and 1 removed since generation") || !edited.stdout.includes("[hxruby:check] OK")) {
    fail(`hxruby:check did not accept edited and removed scaffolds:\n${edited.stdout}${edited.stderr}`);
  }

  // The file on disk differs from the bytes the compiler recorded: a hand edit.
  // The check stops before its compile, so the edit is still on disk.
  writeManifest([...scaffolds, compiled("class RecordedByTheCompiler; end\n")]);
  writeFileSync(logPath, "");
  const drifted = run(activeRuby, [activeRake, "hxruby:check"], { cwd: appRoot, env, allowFailure: true });
  if (drifted.status === 0 || !drifted.stderr.includes("[hxruby:check] ERROR: manifest output checksum drifted: generated/ok.rb") || !drifted.stderr.includes("stopped before compiling")) {
    fail(`hxruby:check accepted drift in generated output:\n${drifted.stdout}${drifted.stderr}`);
  }
  if (readFileSync(logPath, "utf8") !== "") {
    fail(`hxruby:check compiled over a hand-edited output:\n${readFileSync(logPath, "utf8")}`);
  }
}

// `hxruby:clean` removes compiler output only. A generator-written source or
// config file (a scaffold) is user-owned after generation, so the task keeps
// it even when the user has edited it, and keeps its manifest entry.
function smokeCleanTask(unpackedRoot) {
  const appRoot = join(tempRoot, "clean-smoke-app");
  mkdirSync(join(appRoot, ".railshx"), { recursive: true });
  mkdirSync(join(appRoot, "generated"), { recursive: true });
  const ownedPath = join(appRoot, "generated", "owned.rb");
  const scaffoldPath = join(appRoot, "build.hxml");
  writeFileSync(ownedPath, "class Owned; end\n");
  writeFileSync(scaffoldPath, "# generated build file\n");
  writeFileSync(join(appRoot, "generated", "rails_owned.rb"), "class RailsOwned; end\n");
  const scaffoldEntry = {
    output: "build.hxml",
    kind: "app_scaffold",
    source: "hxruby:install",
    sha256: sha256File(scaffoldPath),
  };
  writeFileSync(join(appRoot, ".railshx", "manifest.json"), JSON.stringify({
    version: 1,
    outputs: [
      scaffoldEntry,
      {
        output: "generated/owned.rb",
        kind: "ruby_source",
        source: "reflaxe.ruby:compile",
        sha256: sha256File(ownedPath),
      },
    ],
  }, null, 2) + "\n");
  writeFileSync(scaffoldPath, "# build file edited by the user\n");
  writeFileSync(join(appRoot, "Rakefile"), 'require "hxruby/tasks"\n');
  const env = {
    ...process.env,
    RUBYLIB: [join(unpackedRoot, "lib"), process.env.RUBYLIB].filter(Boolean).join(delimiter),
  };

  const dryRun = run(activeRuby, [activeRake, "hxruby:clean", "DRY_RUN=1"], { cwd: appRoot, env });
  if (!dryRun.stdout.includes("[hxruby:clean] would remove generated/owned.rb") || !existsSync(ownedPath)) {
    fail(`hxruby:clean DRY_RUN=1 did not only list the generated output:\n${dryRun.stdout}`);
  }

  run(activeRuby, [activeRake, "hxruby:clean"], { cwd: appRoot, env });

  if (existsSync(ownedPath)) {
    fail("hxruby:clean did not remove manifest-owned output");
  }
  if (!existsSync(join(appRoot, "generated", "rails_owned.rb"))) {
    fail("hxruby:clean removed a non-manifest-owned file");
  }
  if (readFileSync(scaffoldPath, "utf8") !== "# build file edited by the user\n") {
    fail("hxruby:clean removed or changed a scaffolded config file");
  }
  const manifest = JSON.parse(readFileSync(join(appRoot, ".railshx", "manifest.json"), "utf8"));
  if (JSON.stringify(manifest.outputs) !== JSON.stringify([scaffoldEntry])) {
    fail("hxruby:clean did not keep exactly the scaffold entry in the manifest");
  }
}

function smokeProductionTask(unpackedRoot) {
  const appRoot = join(tempRoot, "production-smoke-app");
  const fakeBin = join(appRoot, "fake-bin");
  const railsBin = join(appRoot, "bin");
  const logPath = join(appRoot, "task.log");
  mkdirSync(fakeBin, { recursive: true });
  mkdirSync(railsBin, { recursive: true });
  writeFileSync(join(appRoot, "build.hxml"), "# fake server build\n");
  writeFileSync(join(appRoot, "build-client.hxml"), "# fake client build\n");
  writeExecutable(join(fakeBin, "haxe"), [
    "#!/usr/bin/env ruby",
    `File.open(ENV.fetch("HXRUBY_TASK_LOG"), "a") { |file| file.puts("haxe #{ARGV.join(' ')}") }`,
  ]);
  writeExecutable(join(railsBin, "rails"), [
    "#!/usr/bin/env ruby",
    `File.open(ENV.fetch("HXRUBY_TASK_LOG"), "a") { |file| file.puts("rails #{ENV.fetch('RAILS_ENV', '')} #{ENV.fetch('SECRET_KEY_BASE_DUMMY', '')} #{ARGV.join(' ')}") }`,
  ]);
  writeFileSync(join(appRoot, "Rakefile"), 'require "hxruby/tasks"\n');

  run(activeRuby, [activeRake, "hxruby:production"], {
    cwd: appRoot,
    env: {
      ...process.env,
      HXRUBY_TASK_LOG: logPath,
      RUBYLIB: [join(unpackedRoot, "lib"), process.env.RUBYLIB].filter(Boolean).join(delimiter),
      PATH: [fakeBin, process.env.PATH].filter(Boolean).join(delimiter),
    },
  });

  const expected = [
    "haxe build.hxml",
    "haxe build-client.hxml",
    "rails production 1 zeitwerk:check",
    "rails production 1 assets:precompile",
  ].join("\n") + "\n";
  const actual = readFileSync(logPath, "utf8");
  if (actual !== expected) {
    fail(`hxruby:production task order mismatch:\nexpected:\n${expected}\nactual:\n${actual}`);
  }
}

function writeExecutable(path, lines) {
  writeFileSync(path, `${lines.join("\n")}\n`);
  chmodSync(path, 0o755);
}
