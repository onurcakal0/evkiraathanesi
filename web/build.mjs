// Ev Kıraathanesi web istemcisinin derleyicisi. Kurallar ve odalar HangiEasy sunucusundadır (hangieasy.com/kiraathane).
//   npm run build          dist/ klasörünü üretir
//   npm run site           üretir ve siteye kopyalar: ../../hangieasy.com/static/kiraathane (başka yer: SITE=yol)
//   npm test               ıstaka ve per testlerini çalıştırır
import { spawnSync } from "node:child_process";
import { cpSync, existsSync, mkdirSync, readdirSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import * as esbuild from "esbuild";

const web = dirname(fileURLToPath(import.meta.url));
const root = dirname(web);
const mode = process.argv[2] ?? "";
const dist = join(web, "dist");

/** Laflar Mac sürümüyle ortaktır: Swift dosyaları ve sesler.json okunur, yalnızca gereken kayıtlar kopyalanır. */
function prepareLines() {
  const clips = JSON.parse(readFileSync(join(root, "Resources/Voices/sesler.json"), "utf8"));
  const used = new Set();
  const parse = (body) => [...body.matchAll(/Line\("([^"]+)"(?:, "[^"]*")?(?:, by: "(\w+)")?(?:, (argo|kufur): true)?\)/g)].map(([, text, by, tone]) => {
    const voices = {};
    for (const [person, files] of Object.entries(clips)) {
      if (files[text] && (!by || by === person)) used.add(voices[person] = files[text]);
    }
    return { text, ...(by && { by }), ...(tone && { [tone]: true }), voices };
  });
  const read = (file) => {
    const source = readFileSync(join(root, "Sources", file), "utf8"), events = {};
    let sohbet = [];
    for (const [, name, nested, body] of source.matchAll(/static let (\w+)(: \[\[Line\]\])? = \[([\s\S]*?)\n {4}\]/g)) {
      if (nested) sohbet = body.split(/^ {8}\[/m).slice(1).map(parse);
      else events[name] = parse(body);
    }
    return { events, sohbet };
  };
  const pisti = read("Pisti/PistiLines.swift"), okey = read("Okey/OkeyLines.swift"), ortak = read("Shared/Muhabbet.swift");
  mkdirSync(join(web, "src/generated"), { recursive: true });
  writeFileSync(join(web, "src/generated/lines.json"), JSON.stringify({
    pisti: pisti.events, okey: okey.events, muhabbet: ortak.events, sohbet: { pisti: pisti.sohbet, ortak: ortak.sohbet },
  }, null, 1));
  return used;
}

const clips = prepareLines();

if (mode === "--test") {
  const out = join(web, "node_modules/.cache/tiles.test.mjs");
  await esbuild.build({ entryPoints: [join(web, "test/tiles.test.ts")], bundle: true, platform: "node", format: "esm", outfile: out });
  process.exit(spawnSync(process.execPath, [out, ...process.argv.slice(3)], { stdio: "inherit" }).status ?? 1);
}

rmSync(dist, { recursive: true, force: true });
mkdirSync(join(dist, "voices"), { recursive: true });
mkdirSync(join(dist, "sounds"), { recursive: true });
for (const file of clips) cpSync(join(root, "Resources/Voices", file), join(dist, "voices", file));
for (const name of ["karistirma", ...[1, 2, 3, 4, 5, 6].map((n) => `tas${n}`)]) cpSync(join(root, `Resources/Sounds/${name}.wav`), join(dist, `sounds/${name}.wav`));
writeFileSync(join(dist, "KAYNAKLAR.txt"), readFileSync(join(web, "src/KAYNAKLAR.txt"), "utf8") + "\n" + readFileSync(join(root, "Resources/Sounds/KAYNAKLAR.txt"), "utf8"));

await esbuild.build({
  entryPoints: { main: join(web, "src/main.ts"), style: join(web, "src/style.css") },
  bundle: true,
  format: "iife",
  target: ["es2022", "safari16"],
  outdir: dist,
  assetNames: "fonts/[name]",
  loader: { ".woff2": "file", ".woff": "empty" },
  minify: true,
  logLevel: "warning",
});

if (mode === "--site") {
  const site = resolve(process.env.SITE ?? join(root, "../hangieasy.com")), target = join(site, "static/kiraathane");
  if (!existsSync(join(site, "app.py"))) throw new Error(`HangiEasy klasörü bulunamadı: ${site}`);
  cpSync(dist, target, { recursive: true });
  // Klasör silinip baştan yazılmaz: iCloud ile eşitlenen klasörde "main 2.js" gibi kopyalar oluşur.
  const wanted = new Set(readdirSync(dist, { recursive: true }).map(String));
  for (const file of readdirSync(target, { recursive: true }).map(String)) if (!wanted.has(file)) rmSync(join(target, file), { recursive: true, force: true });
  console.log("Siteye kopyalandı:", target);
} else console.log("Hazır:", dist);
