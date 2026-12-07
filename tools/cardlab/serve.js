#!/usr/bin/env node
/**
 * Tiny static server for Card Lab. No dependencies.
 * Rebuilds the dashboard on every page load, so editing card data and hitting
 * refresh is the whole workflow.
 *
 *   node tools/cardlab/serve.js   → http://localhost:5180
 */
const http = require("http");
const fs = require("fs");
const os = require("os");
const path = require("path");
const { execFileSync, execFile, exec } = require("child_process");

const PORT = Number(process.env.CARDLAB_PORT) || 5180; // another port only for testing beside a running Lab
const DIR = __dirname;
const ROOT = path.resolve(__dirname, "..", "..");
const OPEN = process.argv.includes("--open");

/** Every LAN address this machine answers on, so a phone on the same wifi can
 *  reach the lab without any tunnelling or hosting. */
function lanUrls() {
  const out = [];
  for (const list of Object.values(os.networkInterfaces())) {
    for (const n of list || []) {
      if (n.family === "IPv4" && !n.internal) out.push(`http://${n.address}:${PORT}`);
    }
  }
  return out;
}


/** Godot's headless importer. Without this an uploaded PNG is invisible.
 *
 * Godot does not load a raw file from res:// - it loads the .import sidecar it
 * generates when the editor (or `--headless --import`) first sees the file. So
 * an upload landed on disk, got committed, and the card went on showing its
 * shared icon, because ResourceLoader.exists() was quite correctly saying no.
 *
 * The path can be overridden with GODOT= for anyone whose install is elsewhere.
 */
const GODOT = process.env.GODOT ||
  "C:/Users/nbens/AppData/Local/Programs/Godot/Godot_v4.7.1-stable_win64_console.exe";

function importArt(id, file) {
  if (!fs.existsSync(GODOT)) {
    console.log("art import: no Godot at " + GODOT + " - set GODOT=<path>. " +
      "The file is saved but the game will not see it until something imports it.");
    return commitArt(id, file);
  }
  execFile(GODOT, ["--headless", "--path", path.join(ROOT, "game"), "--import"],
    { timeout: 180000 }, (err) => {
      if (err) console.log("art import: failed - " + err.message);
      else console.log("art import: " + id + ".png is now visible to the game");
      // Commit either way, and AFTER the import, so the .import sidecar goes in
      // the same commit as the picture. Splitting them leaves a checkout where
      // the art exists and the game cannot see it.
      commitArt(id, file);
    });
}


/** Commit a piece of uploaded art, and try to push it.
 *
 * game/assets/cardart/ is tracked but nothing was putting new files INTO a
 * commit, so every upload sat untracked in the working tree - one careless
 * `rm` or `git clean` from gone. That is not hypothetical: on 2026-08-31 a
 * piece of Nick's art was deleted along with two test files by exactly that
 * command, and because it had never been committed there was nothing to
 * recover.
 *
 * Best effort, and deliberately AFTER the response has already been sent. The
 * upload has succeeded by the time this runs; if git is missing, mid-rebase, or
 * the push is rejected, the artist should never see an error about it. Failures
 * are logged to the server console and nowhere else.
 */
function commitArt(id, file) {
  const opts = { cwd: ROOT, timeout: 60000 };
  execFile("git", ["add", "--", file, file + ".import"], opts, (addErr) => {
    if (addErr) return console.log("art commit: git add failed - " + addErr.message);
    execFile("git", ["commit", "-m",
      "Card art for " + id + " (uploaded from the Card Lab, committed so it "
      + "cannot be lost to a stray rm the way an earlier upload was)"
    ], opts, (cErr) => {
      if (cErr) return console.log("art commit: nothing to commit, or " + cErr.message);
      console.log("art commit: committed " + id + ".png");
      // Push is a bonus, not the point. A local commit already makes the file
      // recoverable; this just gets it off the machine.
      execFile("git", ["push", "origin", "HEAD"], opts, (pErr) => {
        if (pErr) {
          console.log("art commit: committed but not pushed - it will go with "
            + "the next push");
        } else {
          console.log("art commit: pushed " + id + ".png");
        }
      });
    });
  });
}

const { describe } = require("./rewrite-text.js");
const CARDS_FILE = path.join(ROOT, "game", "data", "cards.json");

/** A small JSON body (a card is well under 4 KB), parsed, or a 400. */
function readJson(req, res, then) {
  const chunks = [];
  let size = 0;
  req.on("data", (c) => {
    size += c.length;
    if (size > 64 * 1024) { req.destroy(); return; }
    chunks.push(c);
  });
  req.on("end", () => {
    let v;
    try { v = JSON.parse(Buffer.concat(chunks).toString("utf8")); } catch (e) { v = null; }
    if (!v || typeof v !== "object" || Array.isArray(v)) {
      res.writeHead(400, { "content-type": "text/plain" });
      return res.end("not a card");
    }
    then(v);
  });
}

/** One value the way cards.json writes it: `{"a": 1, "b": [2, 3]}`. */
function fmt(v) {
  if (Array.isArray(v)) return "[" + v.map(fmt).join(", ") + "]";
  if (v && typeof v === "object") {
    return "{" + Object.entries(v).map(([k, x]) => JSON.stringify(k) + ": " + fmt(x)).join(", ") + "}";
  }
  return JSON.stringify(v);
}

/** Only flat values and the small dicts cards already use (condition,
 *  condition_bonus, rule_upgrade); keys are plain snake_case. */
function checkCard(card, depth) {
  for (const [k, v] of Object.entries(card)) {
    if (!/^[a-z_]+$/.test(k)) throw new Error("bad field name: " + k);
    const t = typeof v;
    if (t === "number" && !Number.isFinite(v)) throw new Error(k + " is not a number");
    if (v && t === "object" && !Array.isArray(v) && depth < 2) { checkCard(v, depth + 1); continue; }
    if (!["number", "boolean", "string"].includes(t)) throw new Error(k + " has an unsupported value");
  }
}

/** `src` (the text of a cards.json) with card `id`'s line replaced by `card`. */
function withCard(src, id, card) {
  if (!(id in JSON.parse(src).cards)) throw new Error("no card " + id + " in cards.json");
  const eol = src.includes("\r\n") ? "\r\n" : "\n";
  const lines = src.split(/\r?\n/);
  const i = lines.findIndex((l) => l.trimStart().startsWith(JSON.stringify(id) + ":"));
  if (i < 0) throw new Error("no line for " + id);
  const indent = lines[i].match(/^\s*/)[0];
  const comma = lines[i].trimEnd().endsWith(",") ? "," : "";
  lines[i] = indent + JSON.stringify(id) + ": " + fmt(card) + comma;
  const out = lines.join(eol);
  const back = JSON.parse(out); // never write a file that no longer parses
  if (JSON.stringify(back.cards[id]) !== JSON.stringify(card)) throw new Error("write check failed");
  return out;
}

function saveCard(id, card) {
  checkCard(card, 0);
  if (!String(card.name || "").trim()) throw new Error("a card needs a name");
  fs.writeFileSync(CARDS_FILE, withCard(fs.readFileSync(CARDS_FILE, "utf8"), id, card), "utf8");
  commits = commits.then(() => commitCard(id, card)).catch((e) =>
    console.log("card commit: " + id + " saved but not committed - " + (e.message || e)));
}

/** Commit ONE card's edit and push it (Nick, 2026-12-06: "make card lab edits
 *  commit and push automatically").
 *
 *  Several agents share this checkout and its git index (CLAUDE.md §13), and
 *  cards.json can hold another session's unfinished edits. So this never
 *  commits the file on disk: it takes cards.json as it is in HEAD, changes only
 *  this card's line, and commits that, through a throwaway index so nothing
 *  anyone else has staged goes in. Saves are queued, one commit at a time. */
let commits = Promise.resolve();
const REL = "game/data/cards.json";
function git(args, opts) {
  return new Promise((ok, fail) => {
    const child = execFile("git", args, Object.assign({ cwd: ROOT, timeout: 60000, maxBuffer: 16 << 20 }, opts || {}),
      (err, out, errOut) => err ? fail(new Error(String(errOut || err.message).trim()))
        : ok(opts && opts.raw ? String(out) : String(out).trim()));
    if (opts && opts.input != null) child.stdin.end(opts.input);
  });
}
async function commitCard(id, card) {
  const head = await git(["rev-parse", "HEAD"]);
  const before = await git(["rev-parse", "HEAD:" + REL]);
  const src = await git(["show", "HEAD:" + REL], { raw: true });
  const blob = await git(["hash-object", "-w", "--stdin", "--path", REL], { input: withCard(src, id, card) });
  if (blob === before) return console.log("card commit: " + id + " is unchanged from the last commit");
  const tmpIndex = path.join(os.tmpdir(), "cardlab-index-" + process.pid);
  const env = Object.assign({}, process.env, { GIT_INDEX_FILE: tmpIndex });
  await git(["read-tree", head], { env });
  await git(["update-index", "--cacheinfo", "100644," + blob + "," + REL], { env });
  const tree = await git(["write-tree"], { env });
  fs.rmSync(tmpIndex, { force: true });
  const msg = "Card Lab: " + (card.name || id) + " - " + (card.text || "") +
    "\n\nEdited and saved in the Card Lab; this commit carries only that card's line in " + REL + ".";
  const commit = await git(["commit-tree", tree, "-p", head, "-m", msg]);
  await git(["update-ref", "HEAD", commit, head]); // fails, rather than clobbers, if HEAD moved meanwhile
  // The shared index still holds the old cards.json; point it at the new one so
  // git status doesn't show this commit as a staged undo. Only if nobody else
  // had staged their own version of the file.
  const staged = (await git(["ls-files", "-s", "--", REL])).split(/\s+/)[1];
  if (staged === before) await git(["update-index", "--cacheinfo", "100644," + blob + "," + REL]);
  console.log("card commit: committed " + id + " (" + commit.slice(0, 8) + ")");
  try {
    await git(["push", "origin", "HEAD"]);
    console.log("card commit: pushed " + id);
  } catch (e) {
    console.log("card commit: committed but not pushed - it will go with the next push");
  }
}

http
  .createServer((req, res) => {
    const url = (req.url || "/").split("?")[0];
    if (url === "/" || url === "/index.html" || url === "/cardlab.html") {
      try {
        execFileSync(process.execPath, [path.join(DIR, "build.js")], { stdio: "pipe" });
      } catch (e) {
        res.writeHead(500, { "content-type": "text/plain; charset=utf-8" });
        return res.end("Build failed:\n\n" + (e.stderr || e.message));
      }
      const html = fs.readFileSync(path.join(DIR, "cardlab.html"));
      res.writeHead(200, { "content-type": "text/html; charset=utf-8" });
      return res.end(html);
    }
    // Card art and the shared icons, so the Art tab can actually show them.
    // Read-only, from two fixed folders, and the filename is stripped to its
    // basename first — a static server that will happily read ../../.. is how a
    // dev tool on 0.0.0.0 becomes a way off the machine.
    const asset = url.match(/^\/(art|icon)\/(.+)$/);
    if (asset) {
      const dir = asset[1] === "art"
        ? path.join(ROOT, "game", "assets", "cardart")
        : path.join(ROOT, "game", "assets", "icons");
      const file = path.join(dir, path.basename(decodeURIComponent(asset[2])));
      if (file.startsWith(dir) && fs.existsSync(file)) {
        res.writeHead(200, { "content-type": "image/png", "cache-control": "no-cache" });
        return res.end(fs.readFileSync(file));
      }
      res.writeHead(404);
      return res.end();
    }
    // Alternate art, read-only (Nick, 2026-12-06: "see alternate arts in the
    // card lab"): 3D sprite sheets and the style-test looks. Strict patterns,
    // so neither can be walked out of its folder.
    const a3 = url.match(/^\/art3d\/([A-Za-z0-9_]+)\.png$/);
    const st = url.match(/^\/style\/([a-z0-9]+)\/([A-Za-z0-9_]+)\.png$/);
    if (a3 || st) {
      const file = a3
        ? path.join(ROOT, "game", "assets", "cardart3d", a3[1] + ".png")
        : path.join(ROOT, "design", "concepts", "cards", "style-test", st[1], st[2] + ".png");
      if (fs.existsSync(file)) {
        res.writeHead(200, { "content-type": "image/png", "cache-control": "no-cache" });
        return res.end(fs.readFileSync(file));
      }
      res.writeHead(404);
      return res.end();
    }
    // Concept art (design/concepts/cards/deck/), read-only. The id must match
    // a strict pattern, so this can't be walked out of its folder.
    const con = url.match(/^\/concept\/([A-Za-z0-9_]+)\.png$/);
    if (con) {
      const file = path.join(ROOT, "design", "concepts", "cards", "deck", con[1] + ".png");
      if (fs.existsSync(file)) {
        res.writeHead(200, { "content-type": "image/png", "cache-control": "no-cache" });
        return res.end(fs.readFileSync(file));
      }
      res.writeHead(404);
      return res.end();
    }
    // Upload art for one card, straight from the browser into the game.
    //
    // Nick asked for the Lab to be where he replaces a card's art, and the
    // alternative was a round trip through the file system for every one of 187
    // cards: export, find the folder, get the filename exactly right, refresh.
    // The Lab already knows the id, so it can name the file itself.
    //
    // Writes ONLY to game/assets/cardart/, only .png, and the id is stripped to
    // its basename and checked against a strict pattern first. A dev server
    // bound to 0.0.0.0 that accepts writes is worth being careful about even on
    // a home network.
    // Card editing (Nick, 2026-12-06: "if i make changes in card lab for
    // rebalancing cards i will see those changes in game ... i would like the
    // ability to edit the card all together like timing").
    //
    // POST /describe   {card}  -> the rules text describe() writes for those numbers
    // POST /card/<id>  {card}  -> replaces that card's line in game/data/cards.json
    //
    // The game reads cards.json at start-up, so a saved edit is in the next
    // game you launch. Only an existing card's own line is touched; the file
    // keeps its one-card-per-line shape and is re-parsed before it is written.
    if (req.method === "POST" && (url === "/describe" || /^\/card\/[A-Za-z0-9_]+$/.test(url))) {
      return readJson(req, res, (card) => {
        if (url === "/describe") {
          res.writeHead(200, { "content-type": "text/plain; charset=utf-8" });
          return res.end(describe(card));
        }
        const id = url.slice("/card/".length);
        try {
          saveCard(id, card);
        } catch (e) {
          res.writeHead(400, { "content-type": "text/plain; charset=utf-8" });
          return res.end(String(e.message || e));
        }
        console.log("card edit: saved " + id + " -> " + (card.text || ""));
        res.writeHead(200, { "content-type": "text/plain" });
        res.end("ok");
      });
    }
    const put = url.match(/^\/upload\/([A-Za-z0-9_]+)$/);
    if (put && req.method === "POST") {
      const dir = path.join(ROOT, "game", "assets", "cardart");
      fs.mkdirSync(dir, { recursive: true });
      const file = path.join(dir, put[1] + ".png");
      const chunks = [];
      let size = 0;
      req.on("data", (c) => {
        size += c.length;
        // 12 MB. A 1024x768 PNG is a few hundred KB; anything past this is a
        // mistake or a probe, and an unbounded upload is a way to fill a disk.
        if (size > 12 * 1024 * 1024) { req.destroy(); return; }
        chunks.push(c);
      });
      req.on("end", () => {
        const buf = Buffer.concat(chunks);
        // Check it really is a PNG rather than trusting the extension.
        const png = buf.length > 8 && buf[0] === 0x89 && buf[1] === 0x50 &&
          buf[2] === 0x4e && buf[3] === 0x47;
        if (!png) {
          res.writeHead(400, { "content-type": "text/plain" });
          return res.end("not a PNG");
        }
        // PNG dimensions live in the IHDR chunk: width and height as big-endian
        // 32-bit ints at bytes 16 and 20. Read them so a wrong-shaped export is
        // caught HERE rather than discovered on a card weeks later.
        //
        // This is not hypothetical. The first art uploaded was 768x1024 -
        // portrait, the shape of the CARD - while the art window is 1024x768
        // landscape, the shape of the WINDOW. It went in, committed, and showed
        // up letterboxed with bars either side, and the obvious conclusion was
        // that the upload had not worked.
        const w = buf.readUInt32BE(16), h = buf.readUInt32BE(20);
        const want = 62 / 87, got = w / h;
        const warn = Math.abs(got - want) > 0.08
          ? "saved, but it is " + w + "x" + h + " and the art window is 4:3 " +
            "landscape - export 620x870 PORTRAIT or it will be cropped"
          : "";
        fs.writeFileSync(file, buf);
        console.log("card art: wrote " + put[1] + ".png (" + buf.length + " bytes)");
        res.writeHead(200, { "content-type": "text/plain" });
        res.end(warn || "ok");
        importArt(put[1], file);
      });
      return;
    }

    res.writeHead(404, { "content-type": "text/plain" });
    res.end("not found");
  })
  // 0.0.0.0, not localhost — binding to the loopback only is what stops a phone
  // on the same wifi from opening this. Nothing here is sensitive: it serves one
  // generated page from your own card data, read-only.
  .listen(PORT, "0.0.0.0", () => {
    console.log(`Card Lab   http://localhost:${PORT}`);
    for (const u of lanUrls()) console.log(`  on phone  ${u}`);
    // Plain ASCII: the Windows console mangles non-ASCII punctuation.
    console.log("\n(Windows may ask to allow Node through the firewall - say yes for Private networks.)");
    // --open is for the desktop shortcut: launch the browser only once the
    // server is actually listening, so the first request can't 404.
    if (OPEN) {
      const url = `http://localhost:${PORT}`;
      const cmd = process.platform === "win32" ? `start "" "${url}"`
        : process.platform === "darwin" ? `open "${url}"` : `xdg-open "${url}"`;
      exec(cmd, () => {});
    }
    console.log("\nLeave this window open while you use the lab. Ctrl+C to stop.");
  });
