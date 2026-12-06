// Image previews. image() draws only files inside Herdr's folder (mods get no fs access), so a
// picture is copied there first by store-image.sh / store-image.ps1, named after its contents:
// the image loader caches by path, so a changed file must get a new name.
import { exec, appHome, writeTextFile, window } from "herdr";
import { randomUUID } from "crypto";
import { base64 } from "./base64.js";

// What Herdr's image loader was checked to draw. GIFs animate.
export const IMAGES = new Set(["png", "jpg", "jpeg", "gif", "ico", "bmp", "webp", "tif", "tiff", "svg"]);
// Relative to the app folder, as image() takes it. Not under mods/: Herdr reloads mods on writes there.
export const DIR = "data/files-plus/images";
// exec returns at most 8 MiB of output, and Base64 is 4/3 the size.
const REMOTE_MAX = 6 * 1024 * 1024;

// Prints "same" when the file's checksum and size still match $2, else them, a newline and the file in Base64.
const REMOTE_SH = 'if [ ! -f "$1" ]; then echo "This file is no longer available" >&2; exit 2; fi; s=$(cksum < "$1") || exit 1; s=$(printf %s "$s" | tr -s " " -); '
  + 'if [ "$s" = "$2" ]; then printf same; exit 0; fi; n=${s#*-}; '
  + 'if [ "$n" -gt "$3" ]; then echo "Image too large to preview from another machine ($n bytes)" >&2; exit 3; fi; '
  + 'printf "%s\\n" "$s"; base64 < "$1" | tr -d "\\n"';
const remotePs = (path, stamp) => "& { param($p, $stamp, $max) $ErrorActionPreference = 'Stop'; "
  + "if (-not (Test-Path -LiteralPath $p -PathType Leaf)) { [Console]::Error.Write('This file is no longer available'); exit 2 }; $i = Get-Item -LiteralPath $p; "
  + "$f = [IO.File]::OpenRead($p); try { $h = [Security.Cryptography.SHA1]::Create().ComputeHash($f) } finally { $f.Dispose() }; "
  + "$s = [BitConverter]::ToString($h).Replace('-', '').ToLower() + '-' + $i.Length; "
  + "if ($s -eq $stamp) { [Console]::Out.Write('same'); return }; "
  + "if ($i.Length -gt $max) { [Console]::Error.Write('Image too large to preview from another machine (' + $i.Length + ' bytes)'); exit 3 }; "
  + "[Console]::Out.Write($s + [char]10 + [Convert]::ToBase64String([IO.File]::ReadAllBytes($p))) } "
  + `([Text.Encoding]::UTF8.GetString([Convert]::FromBase64String('${base64(path)}'))) '${stamp.replace(/[^0-9a-z-]/g, "")}' ${REMOTE_MAX}`;

// The first line: the reason, not a PowerShell stack.
const failure = r => new Error(r.stderr.trim().split(/\r?\n/)[0] || "Cannot read this image");

// Copies a file on this machine into DIR (decode: the file holds Base64 and is removed). Returns its image() path.
async function store(file, ext, decode) {
  const dir = `${appHome()}/${DIR}`, scripts = `${appHome()}/mods/files-plus`;
  const r = window()?.platform === "windows"
    ? await exec("powershell", ["-NoProfile", "-NonInteractive", "-ExecutionPolicy", "Bypass", "-File", `${scripts}/store-image.ps1`,
      "-Path", file, "-Dir", dir, "-Ext", ext, ...(decode ? ["-Decode"] : [])])
    : await exec("sh", [`${scripts}/store-image.sh`, file, dir, ext, ...(decode ? ["decode"] : [])]);
  if (r.code !== 0) throw failure(r);
  return `${DIR}/${r.stdout.trim()}`;
}

async function fetchRemote(path, on, stamp) {
  let r;
  try { r = await exec("sh", ["-c", REMOTE_SH, "image", path, stamp, String(REMOTE_MAX)], { on, timeout: 120000 }); }
  catch (e) {
    // A Windows machine reached through herdr-core has no sh.
    if (!String(e).includes("cannot start sh: program not found")) throw e;
    r = await exec("powershell", ["-NoProfile", "-Command", remotePs(path, stamp)], { on, timeout: 120000 });
  }
  if (r.code !== 0) throw failure(r);
  if (r.stdout === "same") return null;
  const at = r.stdout.indexOf("\n");
  return { stamp: r.stdout.slice(0, at).trim(), data: r.stdout.slice(at + 1) };
}

/**
 * Makes the image at `path` (on machine `on`, or this one) drawable.
 * Returns { path, stamp } with path for image(), or `previous` when a remote file hasn't changed.
 * Throws with a message to show.
 */
export async function loadImage(path, ext, on, previous) {
  if (!on) return { path: await store(path, ext, false) };
  const got = await fetchRemote(path, on, previous?.stamp ?? "");
  if (!got) return previous;
  const incoming = `${appHome()}/${DIR}/.incoming-${randomUUID()}.b64`;
  await writeTextFile(incoming, got.data, null);
  return { path: await store(incoming, ext, true), stamp: got.stamp };
}
