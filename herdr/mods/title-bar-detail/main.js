// Hover card for a title-bar item's `detail` (see herdr/sheet-tabs-plus/title-bar.js).
// props: { detail: Section[], note?: string }. A section has `title`, `value`, `note`,
// `note_color`, `columns: [{title, rows: [{label, value, color}]}]` and
// `bars: [{label, value, text, highlight}]`; every part is optional.
import { View, div } from "gpui-kit";
import { h_flex, v_flex } from "gpui-base";
import { props, theme, setShared, closeOverlay } from "herdr";

const CHART_HEIGHT = 72;

function header(s, t) {
  return h_flex().justify_between().items_baseline().gap(12)
    .child(div().font_medium().text_size(12.5).text_color(t.foreground).child(s.title ?? ""))
    .child(div().text_color(t.muted).child(s.value ?? ""));
}

function columns(s, t) {
  return h_flex().gap(18).items_start().children(s.columns.map(col =>
    v_flex().flex_1().min_w(0).gap(3)
      .child(div().text_size(11).text_color(t.dim).child(col.title ?? ""))
      .children((col.rows ?? []).map(row => h_flex().gap(8).justify_between()
        .child(div().min_w(0).truncate().text_color(t[row.color] ?? t.muted)
          .child(row.label ?? ""))
        .child(div().flex_none().text_color(t[row.color] ?? t.foreground)
          .child(row.value ?? ""))))));
}

function bars(s, i, t) {
  const peak = Math.max(0, ...s.bars.map(b => Number(b.value) || 0)) || 1;
  const first = s.bars[0]?.label ?? "", last = s.bars[s.bars.length - 1]?.label ?? "";
  return v_flex().gap(4)
    .child(h_flex().h(CHART_HEIGHT).items_end().gap(2).children(s.bars.map((b, j) =>
      v_flex().id(`bar-${i}-${j}`).flex_1().h_full().justify_end().rounded(2)
        .hover(el => el.bg(t.hover)).tooltip(`${b.label ?? ""}  ${b.text ?? ""}`)
        .child(div().w_full().rounded_t(2)
          .h(Math.max(1, (Number(b.value) || 0) / peak * CHART_HEIGHT))
          .bg(b.highlight ? t.accent : t.muted).opacity(b.highlight ? 1 : 0.55)))))
    .child(h_flex().justify_between().text_size(11).text_color(t.dim)
      .child(div().child(first)).child(div().child(last)));
}

export default class TitleBarDetail extends View {
  init() {
    setShared("title-bar-detail.open", props()?.overlay ?? null);
  }

  async close() {
    setShared("title-bar-detail.open", null);
    setShared("title-bar-detail.hover", false);
  }

  render() {
    const t = theme();
    const p = props() ?? {};
    return v_flex().id("title-bar-detail").w_full().p(14).gap(14).text_size(12)
      .on_hover(hovered => {
        setShared("title-bar-detail.hover", hovered);
        if (!hovered && p.overlay) closeOverlay(p.overlay);
      })
      .children((p.detail ?? []).map((s, i) => v_flex().gap(6)
        .child(header(s, t))
        .when(Boolean(s.note), el => el.child(div().text_size(11)
          .text_color(t[s.note_color] ?? t.muted).child(s.note)))
        .when(Array.isArray(s.columns), el => el.child(columns(s, t)))
        .when(Array.isArray(s.bars) && s.bars.length > 0, el => el.child(bars(s, i, t)))))
      .when(Boolean(p.note), el => el.child(div().text_size(11).text_color(t.dim).child(p.note)));
  }
}
