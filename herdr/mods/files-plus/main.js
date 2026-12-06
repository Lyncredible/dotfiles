// A lazy file browser for the focused pane's folder, with bounded read-only previews.
// files-plus: wrapped source view, rendered Markdown/HTML previews with Mermaid diagrams, image previews
// (animated GIFs too, also from other machines), wider language table.
import { View, div, svg, image } from "gpui-kit";
import { v_flex, h_flex, Editor, EditorState, TextView } from "gpui-base";
import { spaces, panes, focused, exec, readTextFile, writeTextFile, appHome, watchFolder, theme, settings, window, props } from "herdr";
import { splitMermaid, renderToFile, colorsFor } from "./mermaid.js";
import { base64 } from "./base64.js";
import { IMAGES, loadImage } from "./images.js";

function location() {
  const space = spaces().find(s => s.active), f = focused();
  const pane = f?.pane ? panes().find(p => p.pane === f.pane) : null;
  const on = f?.pane === null ? (f.terminal?.includes("/") ? f.terminal.split("/")[0] : null) : space?.machine ?? null;
  return { cwd: pane?.cwd || f?.cwd || space?.folder, on, space: space?.id };
}
const key = () => JSON.stringify(location());
// Names the editor highlights were checked one by one; extensions it doesn't know map to a close grammar or stay plain.
const LANG = { ts: "js", tsx: "js", mts: "js", cts: "js", jsx: "js", mjs: "js", cjs: "js", toml: "yaml", yml: "yaml", jsonc: "json", json5: "json",
  svelte: "html", vue: "html", astro: "html", htm: "html", xhtml: "html", svg: "xml", plist: "xml", h: "c", hpp: "cpp", hh: "cpp", cc: "cpp", cxx: "cpp",
  csharp: "cs", zsh: "zsh", ksh: "bash", mk: "make", el: "lisp", lisp: "lisp", ml: "ocaml", mli: "ocaml", hs: "haskell", rake: "rb", gemspec: "rb" };
const NAMES = { makefile: "make", gnumakefile: "make", gemfile: "rb", rakefile: "rb", ".zshrc": "zsh", ".zprofile": "zsh", ".zshenv": "zsh",
  ".bashrc": "bash", ".bash_profile": "bash", ".profile": "bash" };
const PREVIEW = { md: "markdown", markdown: "markdown", mdx: "markdown", html: "html", htm: "html", svg: "image" };
const extOf = path => { const name = path.split("/").pop(); return name.includes(".") ? name.split(".").pop().toLowerCase() : ""; };
// Pictures with no text to show; SVG has a Source view.
const rasterOf = path => IMAGES.has(extOf(path)) && extOf(path) !== "svg";
const langOf = path => { const name = path.split("/").pop().toLowerCase(), ext = extOf(path); return NAMES[name] ?? LANG[ext] ?? (ext || "txt"); };
const PER_FOLDER = 500, TOTAL = 5000;
// Rendered diagrams. Not under mods/: Herdr reloads mods on writes there and skips images from symlinked mod folders.
const DIAGRAMS = "data/files-plus";
const OPENER = { macos: ["open", []], linux: ["xdg-open", []], windows: ["explorer.exe", []] };

async function directory(path, on) {
  const windowsDirectory = async () => {
    // Windows PowerShell otherwise uses the console code page; exec decodes UTF-8.
    // Links keep directory attributes even when dangling; check their target.
    // Other reparse points (OneDrive's folders) have no LinkType and are folders.
    const r = await exec("powershell", ["-NoProfile", "-Command", "[Console]::OutputEncoding = [System.Text.UTF8Encoding]::new($false); & { param($p) @(Get-ChildItem -LiteralPath $p -Force -ErrorAction Stop | Where-Object Name -ne '.git' | Select-Object -First 501 | ForEach-Object { @{ name=$_.Name; dir=($_.PSIsContainer -and (-not ($_.Attributes -band [IO.FileAttributes]::ReparsePoint) -or -not $_.LinkType -or ($_.Target -and [IO.Directory]::Exists(([IO.Path]::Combine([IO.Path]::GetDirectoryName($_.FullName), $_.Target[0])))))) } }) | ConvertTo-Json -Compress } ([Text.Encoding]::UTF8.GetString([Convert]::FromBase64String('" + base64(path) + "')))"], { on });
    if (r.code !== 0) throw new Error(r.stderr || "Cannot list this folder");
    const result = JSON.parse(r.stdout || "[]");
    return Array.isArray(result) ? result : [result];
  };
  if (!on && window()?.platform === "windows") return windowsDirectory();
  const script = 'n=0; for p in "$1"/* "$1"/.[!.]* "$1"/..?*; do [ -e "$p" ] || [ -L "$p" ] || continue; name=${p##*/}; [ "$name" = .git ] && continue; if [ -d "$p" ]; then kind=d; else kind=f; fi; printf "%s\\0%s\\0" "$kind" "$name"; n=$((n+1)); [ "$n" -gt 500 ] && break; done; test -d "$1"';
  let r;
  try { r = await exec("sh", ["-c", script, "files", path], { on }); }
  catch (e) {
    // A Windows machine reached through herdr-core has no sh.
    if (on && String(e).includes("cannot start sh: program not found")) return windowsDirectory();
    throw e;
  }
  if (r.code !== 0) throw new Error(r.stderr || "Cannot list this folder");
  const fields = r.stdout.split("\0"), out = [];
  for (let i = 0; i + 1 < fields.length; i += 2) out.push({ name: fields[i + 1], dir: fields[i] === "d" });
  return out;
}

export default class Files extends View {
  init(_props, cx) {
    this.saved = new Map();
    this.entries = new Map(); this.folders = new Set(); this.pending = new Set(); this.marks = {};
    this.refresh(cx);
    cx.timer.every(10000, cx => this.refresh(cx));
  }

  watch(root, cx) {
    if (this.on || this.watched === root) return;
    this.watched = root;
    const context = this.context;
    cx.spawn(async cx => {
      try { while (this.context === context) { await watchFolder(root); if (this.current(context)) this.refresh(cx); } }
      catch { if (this.context === context) this.watched = null; }
    });
  }

  current(context) {
    return this.context === context && key() === context.key;
  }

  async loadFolder(path, context) {
    const { on, cwd: root } = context;
    const entries = await directory(path ? `${root}/${path}` : root, on);
    if (!this.current(context) || (path && !this.folders.has(path))) return;
    const used = [...this.entries.entries()].filter(([p]) => p !== path).reduce((n, [, e]) => n + e.length, 0);
    this.entries.set(path, entries.slice(0, Math.max(0, Math.min(PER_FOLDER, TOTAL - used))).sort((a, b) => Number(b.dir) - Number(a.dir) || a.name.localeCompare(b.name)));
    if (entries.length > PER_FOLDER || used + entries.length > TOTAL) this.limited = true;
  }

  refresh(cx) {
    const { cwd, on } = location(), next = key();
    if (next !== this.context?.key) {
      if (this.context) this.saved.set(this.context.key, { folders: this.folders, file: this.file });
      const saved = this.saved.get(next);
      this.context = { key: next, cwd, on }; this.root = cwd; this.on = on; this.entries = new Map(); this.folders = new Set(saved?.folders);
      this.pending = new Set(); this.marks = {}; this.show(null); this.watched = null; this.error = null; this.limited = false;
      this.loading = false;
      if (saved?.file) this.show(saved.file, cx);
    }
    if (!cwd || this.loading) return;
    const context = this.context;
    this.loading = true;
    this.limited = false;
    cx.spawn(async cx => {
      try {
        for (const path of ["", ...this.folders]) {
          if (!this.current(context)) return;
          await this.loadFolder(path, context);
        }
        // Where this folder is inside its repository ("" at the top, "sub/" below it). Marks are kept by
        // the tree's own paths, never absolute ones: Git writes C:/…, Herdr C:\…, and a link's target differs.
        const prefix = await exec("git", ["rev-parse", "--show-prefix"], { cwd, on }).catch(() => null);
        const marks = {};
        if (prefix?.code === 0) {
          const inside = prefix.stdout.replace(/\r?\n$/, "");
          // Writes nothing under .git (index lock, fsmonitor cookie): the folder watch would refresh again.
          const status = await exec("git", ["--no-optional-locks", "-c", "core.fsmonitor=false", "status", "--porcelain=v1", "-z", "--no-renames", "--untracked-files=all"], { cwd, on }).catch(() => null);
          if (status?.code === 0) for (const entry of status.stdout.split("\0").filter(Boolean).slice(0, TOTAL)) {
            const xy = entry.slice(0, 2), path = entry.slice(3);
            if (path.startsWith(inside)) marks[path.slice(inside.length)] = xy === "??" || xy.includes("A") ? "A" : xy.includes("U") ? "U" : xy.includes("D") ? "D" : "M";
          }
        }
        if (!this.current(context)) return;
        this.marks = marks; this.error = null; this.watch(cwd, cx);
        if (this.file && this.raw !== undefined) this.load(cx);
        if (this.file && IMAGES.has(extOf(this.file))) this.loadPicture(cx);
      } catch (e) { if (this.current(context)) this.error = String(e); }
      finally { if (this.context === context) this.loading = false; cx.notify(); }
    });
  }

  toggle(path, cx) {
    if (this.folders.has(path)) {
      for (const folder of [...this.folders]) if (folder === path || folder.startsWith(path + "/")) {
        this.folders.delete(folder);
        this.entries.delete(folder);
      }
    } else {
      this.folders.add(path);
      if (!this.entries.has(path) && !this.pending.has(path)) {
        const context = this.context;
        this.pending.add(path);
        cx.spawn(async cx => {
          try { await this.loadFolder(path, context); }
          catch (e) { if (this.current(context)) this.error = String(e); }
          finally { if (this.context === context) this.pending.delete(path); cx.notify(); }
        });
      }
    }
    cx.notify();
  }

  show(path, cx) {
    this.code?.release(); this.code = null; this.text = null; this.parts = null; this.diagramRun = null; this.raw = undefined;
    this.picture = null; this.pictureError = null; this.pictureRun = null;
    this.file = path; this.fileError = null;
    this.mode = path && (PREVIEW[extOf(path)] || IMAGES.has(extOf(path))) ? "preview" : "source";
    if (path && cx) {
      if (!rasterOf(path)) this.load(cx);
      if (IMAGES.has(extOf(path))) this.loadPicture(cx);
    }
  }

  // Copies the open image where image() can draw it. Runs again on every refresh, like load().
  loadPicture(cx) {
    if (this.pictureRun) return;
    const path = this.file, context = this.context, root = this.root, on = this.on, run = this.pictureRun = {};
    cx.spawn(async cx => {
      try {
        const picture = await loadImage(`${root}/${path}`, extOf(path), on, this.picture);
        if (this.file !== path || !this.current(context)) return;
        if (picture.path !== this.picture?.path) { this.picture = picture; cx.notify(); }
        this.picture.stamp = picture.stamp;
        if (this.pictureError) { this.pictureError = null; cx.notify(); }
      } catch (e) {
        if (this.file === path && this.current(context)) { this.pictureError = String(e?.message ?? e); cx.notify(); }
      } finally { if (this.pictureRun === run) this.pictureRun = null; }
    });
  }

  // Reads the open file. Runs again on every refresh, so a file changed on disk updates in place.
  load(cx) {
    const path = this.file, context = this.context, root = this.root, on = this.on;
    const fail = message => { this.code?.release(); this.code = null; this.text = null; this.parts = null; this.diagramRun = null; this.fileError = message; };
    cx.spawn(async cx => {
      try {
        const text = await readTextFile(`${root}/${path}`, { on });
        if (this.file !== path || !this.current(context) || text === this.raw) return;
        this.raw = text;
        if (text === null) return fail("This file is no longer available");
        if (text.includes("\0")) return fail("Binary file · no text preview");
        const t = theme(), value = text.length > 400000 ? text.slice(0, 400000) + "\n… (file truncated)" : text;
        const before = this.parts;
        this.text = value; this.parts = null; this.diagramRun = null; this.fileError = null;
        if (PREVIEW[extOf(path)] === "markdown") {
          const parts = splitMermaid(value);
          if (parts.some(p => p.kind === "mermaid")) {
            // An unchanged diagram stays on screen while the document renders again.
            for (const p of parts) if (p.kind === "mermaid") p.diagram = before?.find(o => o.kind === "mermaid" && o.text === p.text)?.diagram;
            this.parts = parts; this.renderDiagrams(cx);
          }
        }
        if (this.code) this.code.set_value(value);
        else this.code = EditorState.new({ language: langOf(path), readonly: true, soft_wrap: true, value,
          font_family: settings().font_family, font_size: 12,
          syntax: { keyword: t.ansi5, string: t.ansi2, comment: t.dim, function: t.ansi4, type: t.ansi3, number: t.ansi1, constant: t.ansi6 } });
      } catch {
        if (this.file === path && this.current(context)) { this.raw = undefined; fail("Cannot preview this file (binary, too large, or unreadable)"); }
      }
      finally { cx.notify(); }
    });
  }

  renderDiagrams(cx) {
    // A newer run (the theme changed, the file was read again) makes this one stop.
    const parts = this.parts, colors = colorsFor(theme()), run = this.diagramRun = {};
    this.diagramColors = JSON.stringify(colors);
    for (const p of parts) if (p.kind === "mermaid") p.diagram = p.diagram ?? { loading: true };
    cx.spawn(async cx => {
      for (const p of parts) {
        if (p.kind !== "mermaid") continue;
        if (this.diagramRun !== run) return;
        let diagram;
        try { diagram = await renderToFile(p.text, { appHome: appHome(), dir: DIAGRAMS, colors, writeTextFile, readTextFile }); }
        catch (e) { diagram = { error: String(e?.message ?? e) }; }
        if (this.diagramRun !== run) return;
        p.diagram = diagram;
        cx.notify();
      }
    });
  }

  rows(prefix, depth, out, t) {
    if (out.length >= TOTAL || depth > 40) return out;
    for (const entry of this.entries.get(prefix) ?? []) {
      if (out.length >= TOTAL) break;
      const path = prefix ? `${prefix}/${entry.name}` : entry.name, open = this.folders.has(path), mark = this.marks[path];
      out.push(h_flex().id(`file-${path}`).h(28).flex_none().pl(8 + depth * 18).pr(8).gap(7).items_center().rounded(7).cursor_pointer().hover(s => s.bg(t.hover))
        .on_click((_e, cx) => entry.dir ? this.toggle(path, cx) : this.show(path, cx))
        .child(entry.dir ? svg(`mods/files-plus/chevron-${open ? "down" : "right"}.svg`).size(12).flex_none().text_color(t.dim) : div().w(12).flex_none())
        .child(svg(`mods/files-plus/${entry.dir ? "folder" : "file"}.svg`).size(14).flex_none().text_color(t.muted))
        .child(div().flex_1().min_w(0).truncate().child(entry.name))
        .when(Boolean(mark), el => el.child(div().text_size(11).text_color(mark === "A" ? t.ansi2 : mark === "D" || mark === "U" ? t.ansi1 : t.blocked).child(mark))));
      if (entry.dir && open) this.rows(path, depth + 1, out, t);
    }
    return out;
  }

  render(cx) {
    if (key() !== this.context?.key) this.refresh(cx);
    const t = theme();
    if (this.parts && this.diagramColors !== JSON.stringify(colorsFor(t))) this.renderDiagrams(cx);
    // dotfiles: honor the `bare` prop like Herdr 0.1.20's own Files panel, so it fits the sheet layout.
    const bare = props()?.bare === true;
    return v_flex().id("files").size_full().min_h(0).overflow_hidden().text_color(t.foreground).text_size(13)
      .when(!bare, el => el.rounded(10).bg(t.background).border_1().border_color(t.border))
      .child(h_flex().h(bare ? 32 : 42).flex_none().px(14).gap(8).items_center()
        .when(bare, el => el.text_size(12.5))
        .when(!bare, el => el.border_b(1).border_color(t.border))
        .when(Boolean(this.file), el => el.child(div().id("files-back").w(20).cursor_pointer().text_color(t.muted).on_click((_e, cx) => { this.show(null); cx.notify(); }).child("←")))
        .child((bare ? div().font_medium() : div().font_semibold()).child("Files"))
        .child(div().flex_1().min_w(0).truncate().text_right().text_size(bare ? 12.5 : 12).text_color(t.dim).child(this.file ?? this.root?.split(/[\\/]/).pop() ?? ""))
        .children(this.tools(t)))
      .when(!this.file, el => el.child(v_flex().id("files-tree").flex_1().min_h(0).overflow_y_scrollbar().p(6).children(this.rows("", 0, [], t))
        .when(Boolean(this.error) || !this.entries.get("")?.length, el => el.child(div().p(8).text_size(12).text_color(t.dim).child(this.error || (this.loading ? "Loading files…" : this.root ? "No files" : "No folder"))))
        .when(this.limited, el => el.child(div().p(8).text_size(11).text_color(t.dim).child("File list limited to 500 entries per folder and 5,000 total")))))
      .when(Boolean(this.file), el => el.child(this.viewer(t)));
  }

  viewer(t) {
    const kind = PREVIEW[extOf(this.file)];
    if (rasterOf(this.file) || (kind === "image" && this.mode === "preview")) return this.picturePane(t);
    if (!this.code) return div().p(12).text_color(t.dim).child(this.fileError || "Loading file…");
    if (kind && this.mode === "preview" && this.parts)
      return v_flex().id("files-preview").flex_1().min_h(0).overflow_y_scrollbar().px(16).py(10).gap(10)
        .on_size_change((size, cx) => { if (size.width !== this.previewWidth) { this.previewWidth = size.width; cx.notify(); } })
        .children(this.parts.map((p, i) => p.kind === "markdown"
          ? TextView.markdown(`preview-${this.file}-${i}`, p.text).selectable(true)
          : this.diagram(p, i, t)));
    if (kind && this.mode === "preview")
      return div().id("files-preview").flex_1().min_h(0).px(16).py(10)
        .child((kind === "html" ? TextView.html : TextView.markdown)(`preview-${this.file}`, this.text).selectable(true).scrollable(true).size_full());
    return Editor.new(this.code).flex_1().min_h(0);
  }

  // Shrinks to the pane's width, never grows; small pictures keep their size.
  picturePane(t) {
    if (!this.picture) return div().p(12).text_color(this.pictureError ? t.ansi1 : t.dim).child(this.pictureError || "Loading image…");
    return v_flex().id("files-image").flex_1().min_h(0).overflow_y_scrollbar().p(12).gap(8).items_center()
      .child(image(this.picture.path).max_w_full().flex_none())
      .when(Boolean(this.pictureError), el => el.child(div().text_size(11).text_color(t.ansi1).child(this.pictureError)));
  }

  diagram(p, i, t) {
    const d = p.diagram ?? {};
    if (d.path && d.width && d.height) {
      const w = Math.min(d.width, Math.max(80, (this.previewWidth ?? d.width + 32) - 32));
      return div().id(`diagram-${i}`).flex_none().child(image(d.path).w(w).h(w * d.height / d.width));
    }
    return v_flex().id(`diagram-${i}`).flex_none().gap(4).p(10).rounded(6).border_1().border_color(t.border)
      .child(div().text_size(11).text_color(d.error ? t.ansi1 : t.dim).child(d.error ? `Mermaid: ${d.error}` : "Rendering diagram…"))
      .when(Boolean(d.error), el => el.child(div().text_size(12).font_family(settings().font_family).text_color(t.muted).child(p.text)));
  }

  tools(t) {
    const kind = this.file && this.code ? PREVIEW[extOf(this.file)] : null;
    const button = (id, label, onClick) => div().id(id).px(7).py(2).rounded(6).text_size(11).text_color(t.muted).cursor_pointer()
      .hover(s => s.bg(t.hover)).on_click(onClick).child(label);
    const out = [];
    if (kind) out.push(button("files-mode", this.mode === "preview" ? "Source" : "Preview", (_e, cx) => { this.mode = this.mode === "preview" ? "source" : "preview"; cx.notify(); }));
    const opener = OPENER[window()?.platform];
    if (kind === "html" && !this.on && opener)
      out.push(button("files-browser", "Open in browser", (_e, cx) => {
        // explorer.exe takes forward slashes for switches, so the path uses backslashes only.
        const path = `${this.root}/${this.file}`;
        cx.spawn(async () => { await exec(opener[0], [...opener[1], window()?.platform === "windows" ? path.replace(/\//g, "\\") : path]); });
      }));
    return out;
  }
}
