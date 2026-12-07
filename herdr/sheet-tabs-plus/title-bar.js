// Title-bar items for sheet-tabs-plus, which setup.sh builds from Herdr's shipped sheet-tabs.
// <herdr home>/title-bar-items: one `<seconds> <command>` per line (`#` comments). Each command
// runs through /bin/sh; its stdout is plain text (last line) or JSON
// `{"segments": [{"text": "...", "color": "<theme color>"}], "tooltip": "...", "open": "<url>"}`.
// Items show left of the Files/Changes buttons, in file order.
import { div } from "gpui-kit";
import { h_flex } from "gpui-base";
import { exec, appHome, checking, readTextFile, window } from "herdr";

const TICK_MS = 15000;

export function parseItems(text) {
  return (text ?? "").split("\n").map(line => line.trim())
    .filter(line => line && !line.startsWith("#"))
    .map(line => line.match(/^(\d+)\s+(.+)$/))
    .filter(Boolean)
    .map(([, seconds, command]) => ({ seconds: Math.max(5, Number(seconds)), command }));
}

export function parseOutput(stdout) {
  const text = (stdout ?? "").trim();
  if (!text) return null;
  try {
    const value = JSON.parse(text);
    if (value && Array.isArray(value.segments)) {
      const segments = value.segments.filter(s => typeof s?.text === "string")
        .map(s => ({ text: s.text, color: typeof s.color === "string" ? s.color : null }));
      return {
        segments,
        tooltip: typeof value.tooltip === "string" ? value.tooltip : null,
        open: typeof value.open === "string" ? value.open : null,
      };
    }
  } catch {
    // Plain text.
  }
  return { segments: [{ text: text.split("\n").pop(), color: null }], tooltip: null, open: null };
}

export function startTitleBar(view, cx) {
  view.titleBar = [];
  if (checking()) return;
  tick(view, cx);
  cx.timer.every(TICK_MS, cx => tick(view, cx));
}

// Rereads the config each tick so edits apply live; runs each command when it is due.
function tick(view, cx) {
  cx.spawn(async cx => {
    const items = parseItems(await readTextFile(`${appHome()}/title-bar-items`));
    const old = new Map(view.titleBar.map(item => [item.command, item]));
    view.titleBar = items.map(item =>
      ({ ...item, ...old.get(item.command), seconds: item.seconds }));
    cx.notify();
    const now = Date.now();
    for (const item of view.titleBar) {
      if (item.running || (item.ranAt && now - item.ranAt < item.seconds * 1000)) continue;
      item.running = true;
      item.ranAt = now;
      cx.spawn(async cx => {
        try {
          const r = await exec("/bin/sh", ["-c", item.command], { timeout: 60000 });
          // Empty output hides the item; a failure keeps the last output.
          if (r.code === 0) item.shown = parseOutput(r.stdout);
        } catch {
          // Keep the last output.
        }
        item.running = false;
        cx.notify();
      });
    }
  });
}

function openLink(url) {
  const platform = window()?.platform;
  if (platform === "macos") exec("open", [url]);
  else if (platform === "windows") exec("explorer.exe", [url]);
  else exec("xdg-open", [url]);
}

export function titleBarItems(view, t) {
  const items = (view.titleBar ?? []).filter(item => item.shown);
  return h_flex().flex_none().items_center().children(items.map((item, i) => {
    const { segments, tooltip, open } = item.shown;
    return h_flex().id(`title-bar-${i}`).h(28).px(9).mr(4).gap(5).rounded(7).flex_none()
      .items_center().text_size(12.5).text_color(t.muted)
      .when(Boolean(tooltip), el => el.tooltip(tooltip))
      .when(Boolean(open), el => el.hover(s => s.bg(t.hover))
        .on_mouse_down("left", (_e, cx) => cx.stop_propagation())
        .on_click(() => openLink(open)))
      .children(segments.map(s => div().text_color(t[s.color] ?? t.muted).child(s.text)));
  }));
}
