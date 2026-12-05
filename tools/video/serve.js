// Turns a folder of Godot movie frames (f00000000.png ...) into an .mp4 that
// plays on phones. Godot's own movie writer only makes .avi (MJPEG) and .ogv,
// which iPhones and many Android players refuse. encode.html encodes the frames
// one by one with the browser's WebCodecs (H.264) and writes the MP4 itself,
// so nothing is installed and no frame is dropped.
//   node serve.js <frames dir> <out.mp4> [fps]
// then open http://127.0.0.1:5192/ in a browser; it posts the mp4 back and
// this exits.
const http = require("http"), fs = require("fs"), path = require("path");
const [dir, out, fps = "30"] = process.argv.slice(2);
const frames = fs.readdirSync(dir).filter((f) => /\.png$/.test(f)).sort();
const page = fs.readFileSync(path.join(__dirname, "encode.html"), "utf8")
  .replace("__COUNT__", frames.length).replace("__FPS__", fps);
http.createServer((q, r) => {
  if (q.method === "POST" && q.url === "/done") {
    const c = [];
    q.on("data", (d) => c.push(d));
    q.on("end", () => {
      const buf = Buffer.concat(c);
      fs.writeFileSync(out, buf);
      console.log("MP4 SAVED " + out + " (" + buf.length + " bytes, " + frames.length + " frames)");
      r.end("ok");
      setTimeout(() => process.exit(0), 200);
    });
    return;
  }
  const m = q.url.match(/^\/f\/(\d+)$/);
  if (m && frames[+m[1]]) {
    r.writeHead(200, { "content-type": "image/png" });
    return r.end(fs.readFileSync(path.join(dir, frames[+m[1]])));
  }
  r.writeHead(200, { "content-type": "text/html" });
  r.end(page);
}).listen(5192, "127.0.0.1", () => console.log("ENCODER READY http://127.0.0.1:5192/ (" + frames.length + " frames)"));
