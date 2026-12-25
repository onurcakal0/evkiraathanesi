import { loadSettings } from "./appearance";
import { Deps, Game } from "./game";
import { Wallet } from "./kantin";
import { Connection, OkeyState, PistiState, State } from "./net";
import { OkeyGame } from "./okeyGame";
import { OkeyScene } from "./okeyScene";
import { PistiGame } from "./pistiGame";
import { PistiScene } from "./pistiScene";
import { Sound } from "./sound";
import { TableTalk } from "./talk";
import { T } from "./text";
import { Page, UI } from "./ui";

declare global { interface Window { KIRAATHANE: Page } }

async function main(): Promise<void> {
  const page = window.KIRAATHANE, host = document.getElementById("table")!, root = document.getElementById("ui")!;
  const fail = (text: string) => root.append(Object.assign(document.createElement("p"), { className: "fatal", textContent: text }));
  if (!("io" in window)) return fail(T.noScript);
  // Kartlar canvas'a çizildiği için yazı tipleri önce yüklenmelidir; olmazsa sistem yazı tipi kullanılır.
  await Promise.allSettled(['700 20px "Tinos"', '700 20px "Playfair Display"', '900 20px "Playfair Display"', '700 20px "Caveat"']
    .map((font) => document.fonts.load(font, "AKğış")));

  const settings = loadSettings(), wallet = new Wallet(), sound = new Sound(settings.volume);
  const ui = new UI(root, host, page, sound, settings, wallet);
  const talk = new TableTalk(sound, ui.bubble);
  talk.voicesOn = settings.voices;
  talk.argoOn = settings.argo;
  talk.swearingOn = settings.kufur;
  ui.talk = talk;

  let game: Game | null = null;
  const link: Connection = new Connection(page.kod, {
    state: (s) => {
      if (s.oyun !== page.oyun) return location.reload(); // masada oyun değişti: öteki masa kurulur
      if (game) return game.receive(s);
      try {
        game = build(s);
      } catch (error) {
        console.error(error);
        return fail(T.noWebGL);
      }
      ui.game = game;
      game.start(s);
      document.body.classList.add("ready");
    },
    moment: (m) => game?.moment(m),
    link: (isUp) => ui.linked(isUp),
    needName: (message) => {
      // Masayı kuranın adı biliniyorsa yeniden sorulmaz.
      if (page.tek) ui.sit(T.you);
      else if (page.kuran && message === null && ui.savedName) ui.sit(ui.savedName);
      else ui.askName(message);
    },
    closed: (message) => ui.closed(message),
  });
  ui.link = link;
  ui.refresh();

  function build(s: State): Game {
    const deps: Deps = {
      host, settings, sound, talk, link, wallet,
      changed: () => ui.refresh(), toast: (text) => ui.toast(text), announce: (a) => ui.announce(a), isAtTable: () => ui.isAtTable,
    };
    return (s.oyun === "pisti" ? new PistiGame(deps, new PistiScene(host, settings), s as PistiState)
      : new OkeyGame(deps, new OkeyScene(host, settings), s as OkeyState)) as unknown as Game;
  }

  // Yalnızca yerel geliştirmede: tarayıcı testleri masaya buradan bakar.
  if (["localhost", "127.0.0.1"].includes(location.hostname)) Object.assign(window, { masa: { get game() { return game; }, talk, wallet, ui, link, sound } });
}

void main();
