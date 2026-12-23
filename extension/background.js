import { DEFAULT_CONFIG, isCapturableUrl, sendToApp } from "./lib.js";

const MENU_ID = "dm-download-link";

async function getConfig() {
  return { ...DEFAULT_CONFIG, ...(await chrome.storage.local.get(DEFAULT_CONFIG)) };
}

chrome.runtime.onInstalled.addListener((details) => {
  chrome.contextMenus.create({
    id: MENU_ID,
    title: "Download with NJ Downloader Manager",
    contexts: ["link", "image", "video", "audio"],
  });
  if (details.reason === "install") chrome.runtime.openOptionsPage();
});

chrome.contextMenus.onClicked.addListener(async (info, tab) => {
  if (info.menuItemId !== MENU_ID) return;
  const url = info.linkUrl || info.srcUrl;
  const sent = await sendToApp(await getConfig(), {
    url,
    referer: info.pageUrl || tab?.url,
  });
  if (!sent) await showBadge("!");
});

// Hands off browser-started downloads to the local app. Only cancels the browser
// download if the app accepts (202): if the app is closed, nothing is lost.
chrome.downloads.onCreated.addListener(async (item) => {
  const config = await getConfig();
  if (!config.intercept || !config.token) return;
  const url = item.finalUrl || item.url;
  if (!isCapturableUrl(url) || item.state !== "in_progress") return;

  const sent = await sendToApp(config, { url, referer: item.referrer });
  if (!sent) return;
  try {
    await chrome.downloads.cancel(item.id);
    await chrome.downloads.erase({ id: item.id });
  } catch (error) {
    // Very small files may finish before cancel executes; both states are safe.
    console.warn("Could not cancel browser download", error);
  }
});

async function showBadge(text) {
  await chrome.action.setBadgeBackgroundColor({ color: "#D92335" });
  await chrome.action.setBadgeText({ text });
  setTimeout(() => chrome.action.setBadgeText({ text: "" }), 4000);
}
