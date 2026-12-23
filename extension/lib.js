// Browser-API-independent helpers. Also exercised directly by Node tests.

export const DEFAULT_PORT = 38765;

export const DEFAULT_CONFIG = Object.freeze({
  token: "",
  port: DEFAULT_PORT,
  intercept: true,
});

export function isCapturableUrl(url) {
  try {
    const { protocol } = new URL(url);
    return protocol === "http:" || protocol === "https:" || protocol === "magnet:";
  } catch {
    return false;
  }
}

export function isValidPort(port) {
  return Number.isInteger(port) && port >= 1024 && port <= 65535;
}

export function endpoint(config, path) {
  return `http://127.0.0.1:${config.port}${path}`;
}

/** Sends a download request to the local app. Returns true only when accepted (202). */
export async function sendToApp(config, { url, referer, fileName }, fetchImpl = fetch) {
  if (!config.token || !isCapturableUrl(url)) return false;
  try {
    const response = await fetchImpl(endpoint(config, "/download"), {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        "X-DM-Token": config.token,
      },
      body: JSON.stringify({
        url,
        referer: isCapturableUrl(referer) ? referer : undefined,
        fileName: fileName || undefined,
      }),
    });
    return response.status === 202;
  } catch {
    return false; // App offline: browser download must continue untouched.
  }
}

/** Connection state: "ok", "bad_token", "offline", or "no_token". */
export async function pingApp(config, fetchImpl = fetch) {
  if (!config.token) return "no_token";
  try {
    const response = await fetchImpl(endpoint(config, "/ping"), {
      headers: { "X-DM-Token": config.token },
    });
    if (response.status === 200) return "ok";
    if (response.status === 401) return "bad_token";
    return "offline";
  } catch {
    return "offline";
  }
}

/** Fetches authenticated queue/progress summary from GET /status. Returns null if unavailable. */
export async function fetchAppStatus(config, fetchImpl = fetch) {
  if (!config.token) return null;
  try {
    const response = await fetchImpl(endpoint(config, "/status"), {
      headers: { "X-DM-Token": config.token },
    });
    if (response.status !== 200) return null;
    const data = await response.json();
    if (!data || typeof data !== "object") return null;
    return {
      active: Number(data.active || 0),
      queued: Number(data.queued || 0),
      completed: Number(data.completed || 0),
      failed: Number(data.failed || 0),
      totalSpeedBytes: Number(data.totalSpeedBytes || 0),
      tasks: Array.isArray(data.tasks) ? data.tasks : [],
    };
  } catch {
    return null;
  }
}

export function formatBytes(bytes) {
  if (!Number.isFinite(bytes) || bytes <= 0) return "0 B";
  const units = ["B", "KB", "MB", "GB", "TB"];
  const idx = Math.min(Math.floor(Math.log(bytes) / Math.log(1024)), units.length - 1);
  const val = bytes / Math.pow(1024, idx);
  return `${val >= 10 || idx === 0 ? val.toFixed(0) : val.toFixed(1)} ${units[idx]}`;
}

export const STATUS_TEXT = Object.freeze({
  ok: "Connected to NJ Downloader Manager",
  bad_token: "Invalid pairing token. Check Settings.",
  offline: "App closed or wrong port",
  no_token: "Enter your pairing token in Settings",
});
