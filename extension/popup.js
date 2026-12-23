import { DEFAULT_CONFIG, STATUS_TEXT, fetchAppStatus, formatBytes, pingApp } from "./lib.js";

const intercept = document.getElementById("intercept");
const status = document.getElementById("status");
const dot = document.getElementById("status-dot");
const queueSection = document.getElementById("queue-summary");
const queueCounts = document.getElementById("queue-counts");
const taskList = document.getElementById("task-list");

const config = await chrome.storage.local.get(DEFAULT_CONFIG);
intercept.checked = config.intercept;
intercept.addEventListener("change", () =>
  chrome.storage.local.set({ intercept: intercept.checked }),
);
document.getElementById("options").addEventListener("click", () =>
  chrome.runtime.openOptionsPage(),
);

const ping = await pingApp(config);
status.textContent = STATUS_TEXT[ping];
dot.dataset.state = ping;

if (ping === "ok") {
  const summary = await fetchAppStatus(config);
  if (summary) {
    queueSection.hidden = false;
    const speedText = summary.totalSpeedBytes > 0 ? ` • ${formatBytes(summary.totalSpeedBytes)}/s` : "";
    queueCounts.textContent =
      `Active: ${summary.active} • Queued: ${summary.queued} • Done: ${summary.completed}${speedText}`;
    taskList.innerHTML = "";
    for (const task of summary.tasks) {
      const li = document.createElement("li");
      const name = document.createElement("div");
      name.className = "task-name";
      name.textContent = task.fileName || "download";
      const bar = document.createElement("div");
      bar.className = "progress";
      const fill = document.createElement("div");
      fill.className = "progress-fill";
      const total = Number(task.totalBytes || 0);
      const done = Number(task.downloadedBytes || 0);
      const pct = total > 0 ? Math.min(100, Math.round((done / total) * 100)) : 0;
      fill.style.width = `${pct}%`;
      bar.appendChild(fill);
      li.appendChild(name);
      li.appendChild(bar);
      taskList.appendChild(li);
    }
  }
}
