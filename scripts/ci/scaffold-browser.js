#!/usr/bin/env node

// The pages of `hxruby:scaffold` in Rails and in a real browser.
//
// scripts/ci/scaffold-cli-smoke.js runs the plain scaffold with requests. A
// request does not show that a person can use the pages with Turbo: a form answer
// without a 4xx or 3xx status does nothing in the browser. This gate makes one app
// with a plain scaffold (Note), a `--hotwire` one (Todo) and one in a namespace with
// the views where Rails looks (Admin::Task), runs the generated
// tests in Rails, and then creates, corrects, edits, and deletes a record of each in
// Chromium. A second page shows the live row of the `--hotwire` index.
//
// The gems are those of the todoapp bundle, and the browser is the one of
// `npm run test:todoapp-playwright`.

const { rmSync } = require("node:fs");
const { join, resolve } = require("node:path");
const playwright = require("@playwright/test");
const { spawnSyncBounded: spawnSync, vendoredReflaxeSrc } = require("./lib/haxe-compile");
const { startRailsServer } = require("./lib/rails-browser-server");
const { copyTree, writeRailsHostFiles, writeRuntimeFile } = require("./lib/rails-host-app");
const { requireRailsRanTests } = require("./lib/rails-test-evidence");

const root = resolve(__dirname, "..", "..");
const scaffoldDir = join(root, "test", ".generated", "scaffold_browser");
const appDir = join(root, "test", ".generated", "scaffold_browser_app");
const gemfile = join(root, "examples", "todoapp_rails", "build", "rails", "Gemfile");
const env = { ...process.env, BUNDLE_GEMFILE: gemfile };
const expect = playwright.expect.configure({ timeout: 10_000 });
const inRails = (name) => ({ cwd: appDir, env: { ...env, RAILS_ENV: name } });
let server = null;
let browser = null;

main()
  .then(() => console.log("[scaffold-browser] OK"))
  .catch((error) => {
    console.error(`[scaffold-browser] ${error.stack}`);
    if (server !== null) console.error(server.log().split("\n").slice(-60).join("\n"));
    process.exitCode = 1;
  })
  .finally(async () => {
    server?.stop();
    await browser?.close();
  });

async function main() {
  createApp();
  if (run("bundle", ["check"], { allowFailure: true }).status !== 0) {
    run("bundle", ["install"]);
  }
  run("bundle", ["exec", "ruby", "bin/rails", "db:migrate"], inRails("test"));
  const tests = run("bundle", ["exec", "ruby", "bin/rails", "test", "-v"], { ...inRails("test"), allowFailure: true });
  requireRailsRanTests({
    label: "scaffold-browser",
    appDir,
    requiredFiles: [
      "test/generated/controllers/notes_controller_haxe_test.rb",
      "test/generated/controllers/todos_controller_haxe_test.rb",
      "test/generated/controllers/todo_hotwire_haxe_test.rb",
      "test/generated/controllers/admin/tasks_controller_haxe_test.rb",
    ],
    output: tests.stdout + tests.stderr,
  });

  run("bundle", ["exec", "ruby", "bin/rails", "db:migrate"], inRails("development"));
  server = await startRailsServer({ appDir, env: { ...env, RAILS_ENV: "development" }, path: "/todos" });
  browser = await playwright.chromium.launch();
  await usePages("note");
  await usePages("task", { path: "/admin/tasks" });
  const watcher = await openPage("/todos");
  // Turbo sets the attribute when the server has accepted the stream.
  await expect(watcher.locator("turbo-cable-stream-source[connected]")).toHaveCount(1);
  await usePages("todo", {
    created: async () => {
      await expect(watcher.locator("#todos_list")).toContainText("Buy bread");
      await expect(watcher.locator("#todos_list > div")).toHaveCount(1);
    },
  });
}

/** One record, from the empty index to the empty index. `created` runs when the record is in the database. */
async function usePages(name, { path = `/${name}s`, created = async () => {} } = {}) {
  const page = await openPage(path);
  // Each step stays in one document. A full page load would hide a wrong answer to Turbo.
  await page.evaluate(() => (window.sameDocument = true));
  await page.getByRole("link", { name: `New ${name}` }).click();
  await expect(page).toHaveTitle(`New ${name}`);

  await page.getByLabel("Is completed").check();
  await page.getByRole("button", { name: `Save ${name}` }).click();
  await expect(page.getByText("can't be blank")).toBeVisible();
  await expect(page.getByLabel("Is completed")).toBeChecked();
  await page.getByLabel("Title").fill("Buy bread");
  await page.getByRole("button", { name: `Save ${name}` }).click();
  await expect(page.getByText("was successfully created.")).toBeVisible();
  await expect(page.getByText("Title: Buy bread")).toBeVisible();
  await expect(page.getByText("Is completed: true")).toBeVisible();
  await created();

  await page.getByRole("link", { name: `Edit this ${name}` }).click();
  await expect(page.getByLabel("Title")).toHaveValue("Buy bread");
  await page.getByLabel("Title").fill("");
  await page.getByRole("button", { name: `Save ${name}` }).click();
  await expect(page.getByText("can't be blank")).toBeVisible();
  await page.getByLabel("Title").fill("Bake bread");
  await page.getByLabel("Is completed").uncheck();
  await page.getByRole("button", { name: `Save ${name}` }).click();
  await expect(page.getByText("was successfully updated.")).toBeVisible();
  await expect(page.getByText("Is completed: false")).toBeVisible();

  await page.getByRole("link", { name: `Back to ${name}s` }).click();
  await expect(page.getByText("Title: Bake bread")).toBeVisible();
  await page.getByRole("link", { name: `Show this ${name}` }).click();
  await page.getByRole("button", { name: `Destroy this ${name}` }).click();
  await expect(page.getByText("was successfully destroyed.")).toBeVisible();
  await expect(page.getByText("Bake bread")).toHaveCount(0);
  expect(await page.evaluate(() => window.sameDocument)).toBe(true);
}

async function openPage(path) {
  const page = await browser.newPage({ baseURL: server.baseUrl });
  page.on("pageerror", (error) => {
    console.error(`[scaffold-browser] ${path}: ${error.message}`);
    process.exitCode = 1;
  });
  page.setDefaultTimeout(10_000);
  await page.goto(path);
  return page;
}

function createApp() {
  for (const dir of [scaffoldDir, appDir]) {
    rmSync(dir, { force: true, recursive: true });
  }
  for (const [model, ...flags] of [["Note"], ["Todo", "--hotwire"], ["Admin::Task", "--hotwire", "--rails-views"]]) {
    run("ruby", [
      "-I", join(root, "lib"), join(root, "scripts", "rails", "scaffold.rb"),
      "--model", model, "--fields", "title:String,isCompleted:Bool", "--validate", "title", "--controller", ...flags, "--output", scaffoldDir,
    ]);
  }
  const output = join(scaffoldDir, "ruby");
  run("haxe", [
    "-D", `ruby_output=${output}`, "-cp", join(root, "src"), "-cp", vendoredReflaxeSrc,
    "--macro", "reflaxe.ruby.CompilerBootstrap.Start()", "--macro", "reflaxe.ruby.CompilerInit.Start()",
    "build.hxml",
  ], { cwd: scaffoldDir });
  copyTree(output, appDir);
  writeRailsHostFiles(appDir, {
    railties: ["active_job/railtie", "action_cable/engine", "propshaft", "importmap-rails", "turbo-rails"],
    settings: [
      'config.secret_key_base = "scaffold-browser"',
      "config.logger = Logger.new($stdout) if Rails.env.development?",
      'config.assets.paths << root.join("app/javascript")',
      // The test chooses a free port, so the origin is not known here.
      "config.action_cable.disable_request_forgery_protection = true",
    ],
  });
  const files = {
    "config.ru": 'require_relative "config/environment"\n\nrun Rails.application\n',
    "config/database.yml": ["development", "test"].map((name) => `${name}:\n  adapter: sqlite3\n  database: db/${name}.sqlite3\n`).join("\n"),
    "config/cable.yml": "development:\n  adapter: async\n\ntest:\n  adapter: test\n",
    "config/importmap.rb": 'pin "application"\npin "@hotwired/turbo-rails", to: "turbo.min.js"\n',
    "app/javascript/application.js": 'import "@hotwired/turbo-rails";\n',
    "app/views/layouts/application.html.erb": `<!DOCTYPE html>
<html>
  <head>
    <title><%= content_for(:title) || "Scaffold" %></title>
    <%= csrf_meta_tags %>
    <%= javascript_importmap_tags %>
  </head>
  <body>
    <%= yield %>
  </body>
</html>
`,
  };
  for (const [path, content] of Object.entries(files)) {
    writeRuntimeFile(appDir, path, content);
  }
}

function run(command, args, options = {}) {
  const result = spawnSync(command, args, { cwd: options.cwd ?? root, encoding: "utf8", env: options.env ?? env });
  if (result.status !== 0 && !options.allowFailure) {
    throw new Error(`${command} ${args.join(" ")} failed.\n${result.stdout}${result.stderr}`);
  }
  return result;
}
