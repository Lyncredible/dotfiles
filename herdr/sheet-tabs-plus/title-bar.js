// Title-bar items for sheet-tabs-plus, which setup.sh builds from Herdr's shipped sheet-tabs.
// <herdr home>/title-bar-items: one `<seconds> <command>` per line (`#` comments). Each command
// runs through /bin/sh; its stdout is plain text (last line) or JSON
// `{"segments": [{"text": "...", "color": "<theme color>"}], "tooltip": "...", "open": "<url>",
//   "detail": [...], "note": "..."}`. `detail` sections (see mods/title-bar-detail) show in a
// hover card instead of the tooltip. Items show left of the Files/Changes buttons, in file order.
import { div } from "gpui-kit";
import { h_flex } from "gpui-base";
import { exec, appHome, checking, readTextFile, window, openOverlay, closeOverlay, shared }
  from "herdr";

const TICK_MS = 15000;
const CARD_WIDTH = 420;
const OPEN_DELAY_MS = 400;
const CLOSE_DELAY_MS = 250;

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
        detail: Array.isArray(value.detail) ? value.detail : null,
        note: typeof value.note === "string" ? value.note : null,
      };
    }
  } catch {
    // Plain text.
  }
  const segments = [{ text: text.split("\n").pop(), color: null }];
  return { segments, tooltip: null, open: null, detail: null, note: null };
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

// The card opens below the item after a short rest and closes once the pointer has left both.
function hoverItem(view, item, hovered, cx) {
  view.titleBarHover = hovered ? item : null;
  if (!item.shown?.detail) return;
  cx.timer.after(hovered ? OPEN_DELAY_MS : CLOSE_DELAY_MS, () => {
    const open = shared("title-bar-detail.open");
    if (hovered) {
      const b = view.titleBarBounds;
      if (view.titleBarHover !== item || open || !b) return;
      const x = Math.max(8, b.x + b.width - CARD_WIDTH);
      openOverlay({ mod: "title-bar-detail", kind: "popup", width: CARD_WIDTH,
        at: { x, y: b.y + b.height + 6 },
        props: { detail: item.shown.detail, note: item.shown.note } });
    } else if (open && !view.titleBarHover && !shared("title-bar-detail.hover")) {
      closeOverlay(open);
    }
  });
}

export function titleBarItems(view, t) {
  const items = (view.titleBar ?? []).filter(item => item.shown);
  return h_flex().flex_none().items_center().children(items.map((item, i) => {
    const { segments, tooltip, open, detail } = item.shown;
    return h_flex().id(`title-bar-${i}`).h(28).px(9).mr(4).gap(5).rounded(7).flex_none()
      .items_center().text_size(12.5).text_color(t.muted)
      .on_mouse_move(e => { view.titleBarBounds = e.bounds; })
      .on_hover((hovered, cx) => hoverItem(view, item, hovered, cx))
      .when(Boolean(tooltip) && !detail, el => el.tooltip(tooltip))
      .when(Boolean(open), el => el.hover(s => s.bg(t.hover))
        .on_mouse_down("left", (_e, cx) => cx.stop_propagation())
        .on_click(() => openLink(open)))
      .children(segments.map(s => div().text_color(t[s.color] ?? t.muted).child(s.text)));
  }));
}
