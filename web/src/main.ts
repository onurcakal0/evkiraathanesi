import { loadSettings } from "./appearance";
import { Game } from "./game";
import { TableScene } from "./scene";
import { Sound } from "./sound";
import { TableTalk } from "./talk";
import { T } from "./text";
import { UI } from "./ui";

async function main(): Promise<void> {
  const host = document.getElementById("table")!, root = document.getElementById("ui")!;
  // Kartlar canvas'a çizildiği için yazı tipleri önce yüklenmelidir; olmazsa sistem yazı tipi kullanılır.
  await Promise.allSettled(['700 20px "Tinos"', '700 20px "Playfair Display"', '900 20px "Playfair Display"', '700 20px "Caveat"']
    .map((font) => document.fonts.load(font, "AKğış")));

  const settings = loadSettings();
  let table: TableScene;
  try {
    table = new TableScene(host, settings);
  } catch {
    root.append(Object.assign(document.createElement("p"), { className: "fatal", textContent: T.noWebGL }));
    return;
  }
  const sound = new Sound(settings.volume);
  const ui = new UI(root, host, table, sound, settings);
  const talk = new TableTalk(sound, ui.bubble);
  talk.voicesOn = settings.voices;
  ui.onVoices = (on) => { talk.voicesOn = on; };
  const game = new Game(table, sound, talk, settings, () => ui.refresh());
  ui.game = game;
  table.showSheet(game.state.sheet);
  ui.refresh();
  document.body.classList.add("ready");

  // Yalnızca yerel geliştirmede: tarayıcı testleri masaya buradan bakar.
  if (location.hostname === "localhost") Object.assign(window, { pisti: { game, table, talk } });
}

void main();
