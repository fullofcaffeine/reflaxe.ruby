#!/usr/bin/env node

const { mkdtempSync, mkdirSync, readFileSync, writeFileSync } = require("node:fs");
const { join, resolve } = require("node:path");
const { spawnSync } = require("node:child_process");
const { tmpdir } = require("node:os");

const root = resolve(__dirname, "..", "..");
const workDir = mkdtempSync(join(tmpdir(), "railshx-turbo."));
const srcDir = join(workDir, "src");
const outFile = join(workDir, "turbo_client.js");
mkdirSync(srcDir, { recursive: true });

writeFileSync(join(srcDir, "TurboClient.hx"), [
  "import rails.turbo.Turbo;",
  "import rails.turbo.TurboFrameLoading;",
  "import rails.turbo.TurboFrameTarget;",
  "import rails.turbo.TurboStreamAction;",
  "import rails.turbo.TurboVisitAction;",
  "",
  "class TurboClient {",
  "\tstatic function main():Void {",
  "\t\tTurbo.onBeforeVisit(function(event) {",
  "\t\t\tvar url:Null<String> = event.detail.url;",
  "\t\t\tif (url != null && url.indexOf(\"/admin\") == 0) event.preventDefault();",
  "\t\t});",
  "\t\tTurbo.onBeforeFetchRequest(function(event) {",
  "\t\t\tTurbo.addFetchRequestHeader(event, \"X-RailsHx\", \"typed\");",
  "\t\t});",
  "\t\tTurbo.onSubmitEnd(function(event) {",
  "\t\t\tvar ok:Null<Bool> = event.detail.success;",
  "\t\t\tvar form = event.detail.formSubmission == null ? null : event.detail.formSubmission.formElement;",
  "\t\t});",
  "\t\tTurbo.visit(\"/todos\", { action: TurboVisitAction.Replace, frame: \"todos\", acceptsStreamResponse: true });",
  "\t\tvar frame = Turbo.frameById(\"todos\");",
  "\t\tif (frame != null) {",
  "\t\t\tTurbo.setFrameLoading(frame, TurboFrameLoading.Lazy);",
  "\t\t\tTurbo.setFrameTarget(frame, TurboFrameTarget.Top);",
  "\t\t\tTurbo.setFrameSrc(frame, \"/todos\");",
  "\t\t\tTurbo.reloadFrame(frame);",
  "\t\t}",
  "\t\tTurbo.renderStreamMessage(Turbo.stream(TurboStreamAction.Append, \"todos\", \"<div>typed</div>\"));",
  "\t}",
  "}",
  "",
].join("\n"));

run("haxe", [
  "-cp",
  join(root, "std"),
  "-cp",
  srcDir,
  "-main",
  "TurboClient",
  "-js",
  outFile,
  "--dce=full",
]);

const js = readFileSync(outFile, "utf8");
for (const expected of [
  "turbo:before-visit",
  "turbo:before-fetch-request",
  "Object.assign",
  "X-RailsHx",
  "turbo:submit-end",
  "window.Turbo.visit",
  "window.Turbo.renderStreamMessage",
  "turbo-stream",
  "loading",
  "_top",
]) {
  if (!js.includes(expected)) {
    fail(`compiled Turbo client is missing ${expected}`);
  }
}

runTypedDetailProbe();
checkOldDynamicUses();
console.log("[turbo] OK");

// Runs the compiled client against a page that sends the detail of Turbo 8.0.23:
// a `URL` object, plain-object headers, and a `FetchResponse` with getters.
function runTypedDetailProbe() {
  const probeOut = compile("TurboDetails", [
    "import rails.turbo.Turbo;",
    "class TurboDetails {",
    "\tstatic function log(name:String, value:String):Void js.Browser.console.log(name + \"=\" + value);",
    "\tstatic function main():Void {",
    "\t\tTurbo.onBeforeFetchRequest(function(event) {",
    "\t\t\tvar options = event.detail.fetchOptions;",
    "\t\t\toptions.headers[\"X-Index\"] = \"1\";",
    "\t\t\toptions.headers[\"X-Count\"] = 3;",
    "\t\t\toptions.headers.Accept = options.headers.Accept + \", text/plain\";",
    "\t\t\tTurbo.addFetchRequestHeader(event, \"X-Added\", \"2\");",
    "\t\t\toptions.credentials = \"include\";",
    "\t\t\toptions.body.append(\"added\", \"yes\");",
    "\t\t\tvar form = options.body.formData();",
    "\t\t\tlog(\"body\", form.get(\"title\") + \" \" + form.get(\"added\") + \" \" + (options.body.searchParams() == null));",
    "\t\t\tvar pairs:js.lib.Iterator<Array<String>> = options.body.entries();",
    "\t\t\tlog(\"first\", pairs.next().value.join(\":\"));",
    "\t\t\tvar address:String = event.detail.url;",
    "\t\t\tlog(\"address\", address);",
    "\t\t\tlog(\"path\", event.detail.url.pathname);",
    "\t\t\tevent.detail.url = \"/other\";",
    "\t\t});",
    "\t\tTurbo.onBeforeFetchResponse(function(event) {",
    "\t\t\tvar response = event.detail.fetchResponse;",
    "\t\t\tvar status:Null<Int> = response.statusCode;",
    "\t\t\tlog(\"status\", status + \" \" + response.succeeded + \" \" + response.isHTML + \" \" + response.header(\"X-Test\"));",
    "\t\t});",
    "\t\tTurbo.visit(\"/page\", {frame: \"list\"});",
    "\t\tTurbo.fetchStream(\"/stream\").then(done -> log(\"stream\", Std.string(done)));",
    "\t\tTurbo.fetchStream(\"/missing\").then(done -> log(\"missing\", Std.string(done)));",
    "\t}",
    "}",
  ]);
  const page = `
    const handlers = {};
    const calls = [];
    global.window = global;
    global.document = { baseURI: "http://app.test/a", addEventListener: (name, handler) => { handlers[name] = handler; } };
    window.Turbo = {
      visit: (location, options) => calls.push(["visit", location, options]),
      renderStreamMessage: (html) => calls.push(["render", html]),
    };
    global.fetch = (location, options) => {
      calls.push(["fetch", location, options]);
      return Promise.resolve({ ok: location === "/stream", text: () => Promise.resolve("<turbo-stream>") });
    };
    require(${JSON.stringify(probeOut)});
    const headers = { Accept: "text/html" };
    const detail = { url: new URL("http://app.test/todos?a=1"), fetchOptions: { method: "POST", headers, body: new FormData() } };
    detail.fetchOptions.body.set("title", "Buy");
    handlers["turbo:before-fetch-request"]({ detail });
    class FetchResponse {
      constructor(type) { this.type = type; }
      get statusCode() { return 422; }
      get succeeded() { return false; }
      get isHTML() { return this.type && this.type.match(/html/); }
      header(name) { return name + this.statusCode; }
    }
    for (const type of ["text/html", "text/plain", "", null]) {
      handlers["turbo:before-fetch-response"]({ detail: { fetchResponse: new FetchResponse(type) } });
    }
    setTimeout(() => console.log(JSON.stringify({ url: detail.url.href, isURL: detail.url instanceof URL, headers: detail.fetchOptions.headers, original: headers, calls })), 20);
  `;
  const lines = run("node", ["-e", page]).stdout.trim().split("\n");
  const headers = { Accept: "text/html, text/plain", "X-Index": "1", "X-Count": "3" };
  const expected = [
    "body=Buy yes true",
    "first=title:Buy",
    "address=http://app.test/todos?a=1",
    "path=/todos",
    "status=422 false true X-Test422",
    "status=422 false false X-Test422",
    "status=422 false false X-Test422",
    "status=422 false false X-Test422",
    "missing=false",
    "stream=true",
    JSON.stringify({
      url: "http://app.test/other",
      isURL: true,
      headers: { ...headers, "X-Added": "2" },
      original: headers,
      calls: [
        ["visit", "/page", { frame: "list" }],
        ...["/stream", "/missing"].map((location) => ["fetch", location, { headers: { Accept: "text/vnd.turbo-stream.html" }, credentials: "same-origin" }]),
        ["render", "<turbo-stream>"],
      ],
    }),
  ];
  if (lines.slice().sort().join("\n") !== expected.slice().sort().join("\n")) {
    fail(`typed Turbo details behaved differently:\n${lines.join("\n")}\nexpected:\n${expected.join("\n")}`);
  }
}

// 1.x gave fetchOptions and fetchResponse the type Dynamic. That code still
// compiles, with a warning, and strict mode refuses it.
function checkOldDynamicUses() {
  const source = [
    "import rails.turbo.Turbo;",
    "typedef OwnOptions = { var headers:Dynamic; }",
    "class TurboOldUses {",
    "\tstatic function main():Void {",
    "\t\tTurbo.onBeforeFetchRequest(function(event) {",
    "\t\t\tevent.detail.fetchOptions.duplex = \"half\";",
    "\t\t\tvar duplex:String = event.detail.fetchOptions.duplex;",
    "\t\t\tvar own:OwnOptions = event.detail.fetchOptions;",
    "\t\t});",
    "\t\tTurbo.onSubmitEnd(function(event) {",
    "\t\t\tvar inner:{status:Int} = event.detail.fetchResponse.ownField;",
    "\t\t\tvar response:{statusCode:Int} = event.detail.fetchResponse;",
    "\t\t\tvar loose:Dynamic = event.detail.fetchResponse;",
    "\t\t});",
    "\t}",
    "}",
  ];
  const warnings = compile("TurboOldUses", source, []).warnings;
  for (const line of [6, 7, 8, 11, 12]) {
    if (!new RegExp(`TurboOldUses\\.hx:${line}: .*WDeprecated.*reflaxe_ruby_strict_types`).test(warnings)) {
      fail(`old Dynamic use on line ${line} did not give a deprecation warning:\n${warnings}`);
    }
  }
  const strict = compile("TurboOldUses", source, ["-D", "reflaxe_ruby_strict_types"]);
  if (strict.status === 0 || !strict.warnings.includes("TurboOldUses.hx:6:")) {
    fail(`strict types accepted an unknown Turbo field:\n${strict.warnings}`);
  }
}

// Without `defines` the compile must succeed, and the output path is returned.
function compile(name, lines, defines) {
  const out = join(workDir, `${name}.js`);
  writeFileSync(join(srcDir, `${name}.hx`), lines.join("\n") + "\n");
  const args = ["-cp", join(root, "std"), "-cp", srcDir, "-main", name, "-js", out];
  if (!defines) {
    run("haxe", args);
    return out;
  }
  const result = spawnSync("haxe", [...args, ...defines], { cwd: root, encoding: "utf8" });
  if (defines.length === 0 && result.status !== 0) {
    fail(`${name} no longer compiles:\n${result.stderr}`);
  }
  return { status: result.status, warnings: result.stderr };
}

function run(command, args) {
  const result = spawnSync(command, args, {
    cwd: root,
    encoding: "utf8",
    stdio: ["ignore", "pipe", "pipe"],
  });
  if (result.status !== 0) {
    process.stdout.write(result.stdout);
    process.stderr.write(result.stderr);
    process.exit(result.status ?? 1);
  }
  return result;
}

function fail(message) {
  console.error(`[turbo] ERROR: ${message}`);
  process.exit(1);
}
