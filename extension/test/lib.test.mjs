import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import { test } from "node:test";

import { fetchAppStatus, formatBytes, isCapturableUrl, isValidPort, pingApp, sendToApp } from "../lib.js";

const config = { token: "t".repeat(64), port: 38765 };

const fakeFetch = (status, body, sink = []) => async (url, init) => {
  sink.push({ url, init });
  return { status, json: async () => body };
};

test("only http(s) and magnet URLs are capturable", () => {
  assert.equal(isCapturableUrl("https://a/b"), true);
  assert.equal(isCapturableUrl("http://a/b"), true);
  assert.equal(isCapturableUrl("magnet:?xt=urn:btih:abc"), true);
  for (const bad of ["blob:https://a/1", "data:text/plain,x", "file:///x", "", undefined]) {
    assert.equal(isCapturableUrl(bad), false, String(bad));
  }
});

test("port validation bounds", () => {
  assert.equal(isValidPort(38765), true);
  for (const bad of [80, 70000, 1.5, NaN]) assert.equal(isValidPort(bad), false);
});

test("requests go strictly to 127.0.0.1 with pairing token", async () => {
  const calls = [];
  const ok = await sendToApp(
    config,
    { url: "https://a/b.zip", referer: "https://a/" },
    fakeFetch(202, { status: "accepted" }, calls),
  );
  assert.equal(ok, true);
  assert.equal(calls[0].url, "http://127.0.0.1:38765/download");
  assert.equal(calls[0].init.headers["X-DM-Token"], config.token);
  assert.deepEqual(JSON.parse(calls[0].init.body), {
    url: "https://a/b.zip",
    referer: "https://a/",
  });
});

test("returns false on failure or offline app so browser download continues", async () => {
  assert.equal(await sendToApp(config, { url: "https://a/b" }, fakeFetch(401, {})), false);
  assert.equal(await sendToApp(config, { url: "https://a/b" }, fakeFetch(500, {})), false);
  const offline = async () => {
    throw new TypeError("connection refused");
  };
  assert.equal(await sendToApp(config, { url: "https://a/b" }, offline), false);
});

test("does not send request without token or for blob URLs", async () => {
  const calls = [];
  const fetchImpl = fakeFetch(202, {}, calls);
  assert.equal(await sendToApp({ ...config, token: "" }, { url: "https://a/b" }, fetchImpl), false);
  assert.equal(await sendToApp(config, { url: "blob:https://a/1" }, fetchImpl), false);
  assert.equal(calls.length, 0);
});

test("drops non-http(s) referers", async () => {
  const calls = [];
  await sendToApp(config, { url: "https://a/b", referer: "chrome://x" }, fakeFetch(202, {}, calls));
  assert.equal("referer" in JSON.parse(calls[0].init.body), false);
});

test("ping states", async () => {
  assert.equal(await pingApp(config, fakeFetch(200, { status: "ok" })), "ok");
  assert.equal(await pingApp(config, fakeFetch(401, {})), "bad_token");
  assert.equal(await pingApp(config, fakeFetch(500, {})), "offline");
  assert.equal(await pingApp({ ...config, token: "" }), "no_token");
});

test("fetchAppStatus returns authenticated queue summary and handles errors", async () => {
  const calls = [];
  const summary = await fetchAppStatus(
    config,
    fakeFetch(200, { active: 1, queued: 2, completed: 4, totalSpeedBytes: 2048, tasks: [{ fileName: "a.zip" }] }, calls),
  );
  assert.equal(calls[0].url, "http://127.0.0.1:38765/status");
  assert.equal(calls[0].init.headers["X-DM-Token"], config.token);
  assert.equal(summary.active, 1);
  assert.equal(summary.queued, 2);
  assert.equal(summary.completed, 4);
  assert.equal(summary.tasks[0].fileName, "a.zip");
  assert.equal(await fetchAppStatus(config, fakeFetch(401, {})), null);
  assert.equal(await fetchAppStatus({ ...config, token: "" }), null);
});

test("formatBytes formats readable units", () => {
  assert.equal(formatBytes(0), "0 B");
  assert.equal(formatBytes(512), "512 B");
  assert.equal(formatBytes(2048), "2.0 KB");
  assert.equal(formatBytes(5 * 1024 * 1024), "5.0 MB");
});

test("manifest is MV3 with minimal permissions and NJ branding", async () => {
  const manifest = JSON.parse(await readFile(new URL("../manifest.json", import.meta.url)));
  assert.equal(manifest.manifest_version, 3);
  assert.equal(manifest.name, "NJ Downloader Manager Connector");
  assert.deepEqual(manifest.host_permissions, ["http://127.0.0.1/*"]);
  assert.deepEqual(manifest.permissions, ["downloads", "contextMenus", "storage"]);
  assert.equal(manifest.permissions.includes("cookies"), false);
  assert.equal(manifest.background.type, "module");
});

test("onCreated: cancels only when app accepts, leaves browser download alone otherwise", async () => {
  const listeners = {};
  const on = (name) => ({ addListener: (fn) => (listeners[name] = fn) });
  const log = { canceled: [], erased: [] };
  globalThis.chrome = {
    runtime: { onInstalled: on("installed"), openOptionsPage: () => {} },
    contextMenus: { create: () => {}, onClicked: on("menu") },
    storage: { local: { get: async () => ({ token: "t".repeat(64), port: 38765, intercept: true }) } },
    downloads: {
      onCreated: on("created"),
      cancel: async (id) => log.canceled.push(id),
      erase: async (q) => log.erased.push(q.id),
    },
    action: { setBadgeBackgroundColor: async () => {}, setBadgeText: async () => {} },
  };

  const calls = [];
  let status = 202;
  globalThis.fetch = async (url, init) => {
    calls.push({ url, init });
    return { status };
  };
  await import("../background.js");

  await listeners.created({ id: 1, url: "https://a/b.zip", state: "in_progress", referrer: "https://a/" });
  assert.deepEqual(log.canceled, [1]);
  assert.deepEqual(log.erased, [1]);

  status = 401;
  await listeners.created({ id: 2, url: "https://a/c.zip", state: "in_progress" });
  assert.deepEqual(log.canceled, [1], "rejected download must stay in browser");

  await listeners.created({ id: 3, url: "blob:https://a/1", state: "in_progress" });
  assert.equal(calls.length, 2, "blob URLs must not be sent");
});
