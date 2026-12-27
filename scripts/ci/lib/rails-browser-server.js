// The Rails server of a browser gate: puma on a free port, and the wait for its
// first page. `server.log()` is what the server printed.

const { spawn } = require("node:child_process");
const net = require("node:net");

const servers = new Set();

for (const signal of ["SIGINT", "SIGTERM"]) {
  process.on(signal, () => {
    for (const server of servers) server.kill("SIGTERM");
    process.exit(1);
  });
}

/** Starts the app in `appDir`, and returns when `path` answers. The caller stops the server, also after an error. */
async function startRailsServer({ appDir, env, path }) {
  const port = await freePort();
  const child = spawn("bundle", ["exec", "puma", "-b", `tcp://127.0.0.1:${port}`, "-t", "1:8", "config.ru"], {
    cwd: appDir, env, stdio: ["ignore", "pipe", "pipe"],
  });
  servers.add(child);
  let log = "";
  child.stdout.on("data", (chunk) => (log += chunk));
  child.stderr.on("data", (chunk) => (log += chunk));
  const stop = () => {
    servers.delete(child);
    child.kill("SIGTERM");
  };
  const baseUrl = `http://127.0.0.1:${port}`;
  try {
    await ready(child, baseUrl + path);
  } catch (error) {
    stop();
    throw new Error(`${error.message}\n${log}`);
  }
  return { baseUrl, log: () => log, stop };
}

async function ready(child, url) {
  const deadline = Date.now() + 45_000;
  let last = "no answer";
  while (Date.now() < deadline) {
    if (child.exitCode !== null) throw new Error(`the server stopped with ${child.exitCode}.`);
    try {
      const response = await fetch(url);
      if (response.ok) return;
      last = `HTTP ${response.status}`;
    } catch (error) {
      last = error.message;
    }
    await new Promise((done) => setTimeout(done, 300));
  }
  throw new Error(`${url} was not ready: ${last}.`);
}

function freePort() {
  return new Promise((done, failed) => {
    const probe = net.createServer();
    probe.once("error", failed);
    probe.listen(0, "127.0.0.1", () => {
      const { port } = probe.address();
      probe.close(() => done(port));
    });
  });
}

module.exports = { startRailsServer };
