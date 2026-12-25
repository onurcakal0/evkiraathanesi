// Ev Kıraathanesi web sürümünün derleyicisi.
//   npm run build   dist/ klasörünü ve Itch.io'ya yüklenecek zip dosyasını üretir
//   npm run dev     http://localhost:8123 adresinde açar, değişince yeniden derler
//   npm test        kural testlerini çalıştırır
import { execFileSync, spawnSync } from "node:child_process";
import { cpSync, existsSync, mkdirSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import * as esbuild from "esbuild";

const web = dirname(fileURLToPath(import.meta.url));
const root = dirname(web);
const mode = process.argv[2] ?? "";
// Geliştirme çıktısı ayrı durur; yayın paketine karışmaz.
const dist = join(web, mode === "--serve" ? ".dev" : "dist");

/** Laflar Mac sürümüyle ortaktır: PistiLines.swift ve sesler.json okunur, yalnızca gereken kayıtlar kopyalanır. */
function prepareLines() {
  const source = readFileSync(join(root, "Sources/Pisti/PistiLines.swift"), "utf8");
  const clips = JSON.parse(readFileSync(join(root, "Resources/Voices/sesler.json"), "utf8"));
  const events = {};
  const used = new Set();
  for (const [, event, body] of source.matchAll(/static let (\w+) = \[([\s\S]*?)\n {4}\]/g)) {
    events[event] = [...body.matchAll(/Line\("([^"]+)"/g)].map(([, text]) => {
      const voices = {};
      for (const [person, files] of Object.entries(clips)) {
        if (files[text]) {
          voices[person] = files[text];
          used.add(files[text]);
        }
      }
      return { text, voices };
    });
  }
  mkdirSync(join(web, "src/generated"), { recursive: true });
  writeFileSync(join(web, "src/generated/lines.json"), JSON.stringify(events, null, 1));
  return used;
}

const clips = prepareLines();

if (mode === "--test") {
  const out = join(web, "node_modules/.cache/engine.test.mjs");
  await esbuild.build({ entryPoints: [join(web, "test/engine.test.ts")], bundle: true, platform: "node", format: "esm", outfile: out });
  process.exit(spawnSync(process.execPath, [out, ...process.argv.slice(3)], { stdio: "inherit" }).status ?? 1);
}

rmSync(dist, { recursive: true, force: true });
mkdirSync(join(dist, "voices"), { recursive: true });
for (const file of clips) cpSync(join(root, "Resources/Voices", file), join(dist, "voices", file));
cpSync(join(web, "src/index.html"), join(dist, "index.html"));
cpSync(join(web, "src/KAYNAKLAR.txt"), join(dist, "KAYNAKLAR.txt"));

const options = {
  entryPoints: { main: join(web, "src/main.ts"), style: join(web, "src/style.css") },
  bundle: true,
  format: "iife",
  target: ["es2022", "safari16"],
  outdir: dist,
  assetNames: "fonts/[name]",
  loader: { ".woff2": "file", ".woff": "empty" },
  minify: mode !== "--serve",
  sourcemap: mode === "--serve",
  logLevel: "warning",
};

if (mode === "--serve") {
  const context = await esbuild.context(options);
  await context.watch();
  const { port } = await context.serve({ servedir: dist, host: "127.0.0.1", port: 8123 });
  console.log(`http://localhost:${port}`);
} else {
  await esbuild.build(options);
  const zip = join(web, "ev-kiraathanesi-web.zip");
  if (existsSync(zip)) rmSync(zip);
  execFileSync("zip", ["-qr", zip, "."], { cwd: dist });
  console.log("Hazır:", zip);
}
