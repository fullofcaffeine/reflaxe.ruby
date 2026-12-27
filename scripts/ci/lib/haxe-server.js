"use strict";

// Starts and stops the `haxe --wait` servers of the CI gates. A gate that starts
// a server calls `stopServers` in `finally` and when a signal ends it.

const { spawn } = require("node:child_process");
const net = require("node:net");
const { resolve } = require("node:path");
const { killProcessGroup, spawnBounded } = require("./haxe-compile");

const root = resolve(__dirname, "..", "..", "..");
const servers = new Set();

function describeServer(server) {
  if (server.exitCode != null) return `server process ${server.pid} exited with ${server.exitCode}`;
  if (server.signalCode != null) return `server process ${server.pid} was stopped by ${server.signalCode}`;
  return `server process ${server.pid} is running`;
}

function freePort() {
  return new Promise((resolvePromise, reject) => {
    const probe = net.createServer();
    probe.once("error", reject);
    probe.listen(0, "127.0.0.1", () => {
      const { port } = probe.address();
      probe.close(() => resolvePromise(port));
    });
  });
}

// Starts a server that this scenario owns. `freePort` closes its probe before
// `haxe --wait` binds the port, so another process can take the port in
// between. If that process is another compile server (a second gate on a
// shared machine), its owner stops it in the middle of our compile. If it is
// any other program, `haxe --connect` accepts its answer and exits with 0. So a
// start counts only when the port answers with the version of Haxe, and our own
// process is still alive after that request: a server that did not bind exits.
async function startOwnServer(options = {}) {
  let lastError = null;
  for (let attempt = 0; attempt < 5; attempt += 1) {
    const port = await freePort();
    try {
      return { server: await startServer(port, options), port };
    } catch (error) {
      lastError = error;
    }
  }
  throw lastError;
}

// `haxe` can be the lix shim, a Node process that starts the real compiler, so
// the server gets its own process group and the whole group is stopped.
async function startServer(port, { cwd = root, env = process.env } = {}) {
  if (await canConnect(port)) {
    throw new Error(`port ${port} already has a listener that is not our haxe --wait.`);
  }
  const server = spawn("haxe", ["--wait", String(port)], { cwd, env, detached: process.platform !== "win32", stdio: "ignore" });
  servers.add(server);
  let startError = null;
  server.on("error", (error) => {
    startError = error;
  });
  const deadline = Date.now() + 30000;
  const exited = () => server.exitCode != null || server.signalCode != null;
  while (Date.now() < deadline && startError == null && !exited()) {
    if (await canConnect(port)) {
      const [answer, expected] = await Promise.all([haxeVersion(["--connect", String(port)]), haxeVersion([])]);
      if (answer !== expected) {
        stopServer(server);
        throw new Error(`port ${port} belongs to another program: it answered ${JSON.stringify(answer.slice(0, 200))} and not ${expected}.`);
      }
      if (!exited() && startError == null) {
        return server;
      }
      break;
    }
    await new Promise((resolvePromise) => setTimeout(resolvePromise, 100));
  }
  stopServer(server);
  if (exited()) {
    throw new Error(`haxe --wait ${port} exited (${describeServer(server)}) before it served the port; another process owns that port.`);
  }
  throw new Error(startError ? `Unable to start haxe --wait: ${startError.message}` : `haxe --wait ${port} did not accept connections within 30s.`);
}

// What `haxe -version` prints, through the server that `connect` names. A program
// that takes the request and never answers must not stop the gate.
async function haxeVersion(connect) {
  const { stdout, stderr } = await spawnBounded("haxe", [...connect, "-version"], { cwd: root, timeout: 30000 });
  return `${stdout}${stderr}`.trim();
}

function canConnect(port) {
  return new Promise((resolvePromise) => {
    const socket = net.connect(port, "127.0.0.1");
    socket.once("connect", () => {
      socket.destroy();
      resolvePromise(true);
    });
    socket.once("error", () => resolvePromise(false));
  });
}

function stopServer(server) {
  if (servers.delete(server)) {
    killProcessGroup(server);
  }
}

function stopServers() {
  for (const server of [...servers]) {
    stopServer(server);
  }
}

module.exports = { canConnect, describeServer, startOwnServer, startServer, stopServer, stopServers };
