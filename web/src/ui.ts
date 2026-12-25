import { BACKS, DEFAULTS, FACES, FELTS, PATTERNS, saveSettings, Settings, WOODS } from "./appearance";
import { cardBack, cardFace } from "./cardArt";
import { FULL_DECK, TARGETS } from "./engine";
import { Game } from "./game";
import { TableScene } from "./scene";
import { Sound } from "./sound";
import { paper } from "./tableArt";
import { TableTalk } from "./talk";
import { T } from "./text";

type Child = Node | string | null | undefined | false;

function el<K extends keyof HTMLElementTagNameMap>(tag: K, props: Partial<Omit<HTMLElementTagNameMap[K], "style">> & { className?: string } = {}, ...children: Child[]): HTMLElementTagNameMap[K] {
  const node = document.createElement(tag);
  Object.assign(node, props);
  node.append(...children.filter((c): c is Node | string => Boolean(c)));
  return node;
}

const ICONS = {
  menu: "M12 5V1L6 6l6 5V7a5 5 0 1 1-5 5H5a7 7 0 1 0 7-7z",
  gear: "M19.4 13a7.6 7.6 0 0 0 0-2l2.1-1.6-2-3.5-2.5 1a7.4 7.4 0 0 0-1.7-1L15 3.3h-4l-.4 2.6a7.4 7.4 0 0 0-1.7 1l-2.5-1-2 3.5L6.600 11a7.600 7.600 0 0 0 0 2l-2.200 1.600 2 3.500 2.500-1a7.400 7.400 0 0 0 1.700 1l.4 2.600h4l.4-2.600a7.400 7.400 0 0 0 1.700-1l2.500 1 2-3.500zM13 15.500a3.500 3.500 0 1 1 0-7 3.500 3.500 0 0 1 0 7z",
};

function iconButton(path: string, label: string, onclick: () => void): HTMLButtonElement {
  const button = el("button", { className: "icon", title: label, onclick });
  button.setAttribute("aria-label", label);
  button.innerHTML = `<svg viewBox="0 0 24 24" aria-hidden="true"><path d="${path}"/></svg>`;
  return button;
}

/** Menü, üst çubuk, yazboz, ayarlar ve baloncuklar. Durum değişince ilgili parça yeniden kurulur. */
export class UI {
  private readonly bubbles = new Map<number, HTMLElement>();
  private readonly bubbleLayer = el("div", { className: "bubbles" });
  private readonly bar = el("header", { className: "bar" });
  private readonly info = el("div", { className: "info" });
  private readonly hint = el("p", { className: "hint", hidden: true }, T.yourTurn);
  private readonly overlay = el("div", { className: "overlay" });
  private showsMenu = true;
  private showsSettings = false;
  private showsSheet = false;
  private overlayKey = "";
  game!: Game;

  constructor(root: HTMLElement, private readonly host: HTMLElement, private readonly table: TableScene, private readonly sound: Sound, private readonly settings: Settings) {
    this.hint.setAttribute("role", "status");
    this.bar.append(
      el("div", { className: "icons" }, iconButton(ICONS.menu, T.newGame, () => this.open("menu")), iconButton(ICONS.gear, T.customize, () => this.open("settings"))),
      this.info);
    root.append(this.bubbleLayer, this.bar, this.hint, el("p", { className: "rotate" }, T.rotate), this.overlay);

    addEventListener("pointerdown", () => sound.unlock(), { capture: true });
    addEventListener("keydown", (e) => {
      sound.unlock();
      if (e.key === "Escape") this.closeTop();
    });
    host.addEventListener("pointermove", (e) => {
      if (e.pointerType !== "mouse") return;
      const pick = this.canPoint ? table.pick(e.clientX, e.clientY) : null;
      table.setHovered(pick?.kind === "card" && this.game.state.isHumanTurn ? pick.index : -1);
      host.style.cursor = pick && (pick.kind === "yazboz" || this.game.state.isHumanTurn) ? "pointer" : "";
    });
    host.addEventListener("pointerleave", () => table.setHovered(-1));
    host.addEventListener("click", (e) => {
      if (!this.canPoint) return;
      const pick = table.pick(e.clientX, e.clientY);
      if (pick?.kind === "yazboz") this.open("sheet");
      else if (pick?.kind === "card") this.game.play(pick.index);
    });
  }

  private get canPoint(): boolean { return !this.showsMenu && !this.showsSettings && !this.showsSheet && !this.game.state.result; }

  private open(what: "menu" | "settings" | "sheet"): void {
    if (what === "menu") this.showsMenu = true;
    if (what === "settings") this.showsSettings = !this.showsSettings;
    if (what === "sheet") this.showsSheet = true;
    this.refresh();
  }

  private closeTop(): void {
    if (this.showsSettings) this.showsSettings = false;
    else if (this.showsSheet) this.showsSheet = false;
    else if (this.showsMenu && this.game.state.isRunning) this.showsMenu = false;
    this.refresh();
  }

  refresh(): void {
    const s = this.game.state;
    this.bar.hidden = this.showsMenu;
    this.info.replaceChildren(el("span", {}, T.deck(s.deckCount)), el("strong", {}, T.playingTo(s.target)));
    this.hint.hidden = !s.isHumanTurn || !this.canPoint;
    this.bubbleLayer.hidden = this.showsMenu;

    // Üstteki pencere yalnızca türü veya içeriği değişince yeniden kurulur; odak ve kaydırma kaybolmaz.
    const view = this.showsSettings ? "settings" : this.showsMenu ? "menu" : s.result ? "result" : this.showsSheet ? "sheet" : "";
    const key = view === "menu" ? `menu${s.isRunning}` : view === "result" || view === "sheet" ? view + JSON.stringify(s.sheet) : view;
    if (key === this.overlayKey) return;
    this.overlayKey = key;
    this.overlay.className = `overlay ${view}`;
    this.overlay.replaceChildren(...(view === "menu" ? [this.menu()] : view === "settings" ? [this.settingsPanel()] : view ? [this.sheetView(view === "result")] : []));
  }

  // --- Menü

  private menu(): HTMLElement {
    const subtitle = el("p", { className: "subtitle" }, T.reaches(this.settings.target));
    const mode = (players: 2 | 4, title: string, detail: string) => el("button", {
      className: "mode",
      onclick: () => {
        this.showsMenu = this.showsSheet = false;
        this.game.start(players);
        this.refresh();
      },
    }, el("span", { className: "people", ariaHidden: "true" }, ...Array.from({ length: players }, () => el("i"))), el("b", {}, title), el("small", {}, detail));
    return el("section", { className: "menu-box" },
      el("h1", {}, T.title), subtitle,
      el("h2", {}, T.target),
      this.chips(TARGETS.map((n) => ({ id: String(n), title: String(n) })), () => String(this.settings.target), (id) => {
        this.settings.target = Number(id);
        subtitle.textContent = T.reaches(this.settings.target);
        saveSettings(this.settings);
      }),
      el("div", { className: "modes" }, mode(2, T.duel, T.duelDetail), mode(4, T.four, T.fourDetail)),
      el("div", { className: "row" },
        el("button", { className: "ghost", onclick: () => this.open("settings") }, T.customize),
        this.game.state.isRunning && el("button", { className: "ghost", onclick: () => this.closeTop() }, T.resume)));
  }

  private chips(options: { id: string; title: string }[], current: () => string, choose: (id: string) => void): HTMLElement {
    const row = el("div", { className: "chips" });
    const buttons = options.map((o) => el("button", {
      className: "chip",
      onclick: () => { choose(o.id); mark(); },
    }, o.title));
    const mark = () => buttons.forEach((b, i) => b.setAttribute("aria-pressed", String(options[i]!.id === current())));
    mark();
    row.append(...buttons);
    return row;
  }

  // --- Yazboz

  private sheetView(isResult: boolean): HTMLElement {
    const s = this.game.state;
    const canvas = paper(s.sheet);
    canvas.className = "paper";
    canvas.setAttribute("role", "img");
    canvas.setAttribute("aria-label", `${T.sheet}. ${s.sheet.columns.map((c, i) => `${c}: ${s.sheet.totals[i]}`).join(", ")}`);
    const box = el("section", { className: "sheet-box" }, canvas);
    if (!isResult) {
      const close = () => { this.showsSheet = false; this.refresh(); };
      this.overlay.onclick = (e) => { if (e.target !== button) close(); };
      const button = el("button", { className: "gold", onclick: close }, T.closeSheet);
      box.append(button);
      return box;
    }
    this.overlay.onclick = null;
    const best = Math.max(...s.result!.scores.map((x) => x.total));
    const next = el("button", {
      className: "gold",
      onclick: () => {
        this.showsSheet = false;
        if (s.winner !== null) this.showsMenu = true;
        else this.game.continue();
        s.result = null;
        this.refresh();
      },
    }, s.winner === null ? T.nextHand : T.newGame);
    box.append(el("div", { className: "report" },
      el("h2", {}, s.winner === null ? T.handOver : s.winner === 0 ? T.youWon : T.won(s.names[s.winner]!)),
      ...s.result!.scores.map((score, i) => el("div", { className: score.total === best ? "entry best" : "entry" },
        el("b", {}, s.names[i]!), el("b", { className: "value" }, `+${score.total}`), el("small", {}, T.detail(score)))),
      next));
    setTimeout(() => next.focus({ preventScroll: true }));
    return box;
  }

  // --- Ayarlar

  private settingsPanel(): HTMLElement {
    this.overlay.onclick = null;
    const s = this.settings;
    const changed = () => { this.table.apply(s); saveSettings(s); };
    const section = (title: string, options: readonly { id: string; title: string; hex?: number }[], key: "felt" | "wood" | "pattern" | "back" | "face", picture?: (id: string) => HTMLCanvasElement) => {
      const value = el("span");
      const row = el("div", { className: "swatches" });
      const paint = () => {
        value.textContent = options.find((o) => o.id === s[key])!.title;
        row.replaceChildren(...options.map((o) => {
          const b = el("button", { className: picture ? "thumb" : "swatch", title: o.title, onclick: () => { (s[key] as string) = o.id; changed(); repaint(); } });
          b.setAttribute("aria-label", o.title);
          b.setAttribute("aria-pressed", String(o.id === s[key]));
          if (picture) b.append(picture(o.id));
          else b.style.setProperty("--c", `#${o.hex!.toString(16).padStart(6, "0")}`);
          return b;
        }));
      };
      paints.push(paint);
      return el("fieldset", {}, el("legend", {}, title, value), row);
    };
    const paints: (() => void)[] = [];
    const repaint = () => paints.forEach((p) => p());
    const seven = FULL_DECK.find((c) => c.suit === 1 && c.rank === 7)!;

    const level = el("span");
    const volume = el("input", { type: "range", min: "0", max: "100", value: String(Math.round(s.volume * 100)) });
    volume.setAttribute("aria-label", T.volume);
    const showLevel = () => { level.textContent = s.volume === 0 ? T.muted : `%${Math.round(s.volume * 100)}`; };
    volume.oninput = () => { s.volume = Number(volume.value) / 100; this.sound.setVolume(s.volume); showLevel(); };
    volume.onchange = () => { this.sound.play("collect"); saveSettings(s); };
    const voices = el("input", { type: "checkbox", checked: s.voices });
    voices.onchange = () => { s.voices = voices.checked; this.onVoices(s.voices); saveSettings(s); };
    showLevel();

    const panel = el("section", { className: "panel" },
      el("div", { className: "panel-head" }, el("h2", {}, T.customize), el("button", { className: "gold", onclick: () => this.closeTop() }, T.done)),
      section(T.felt, FELTS, "felt"), section(T.wood, WOODS, "wood"),
      section(T.pattern, PATTERNS, "pattern", (id) => cardBack(id as Settings["pattern"], s.back, 0.2)),
      section(T.back, BACKS, "back"),
      section(T.face, FACES, "face", (id) => cardFace(seven, id as Settings["face"], 0.2)),
      el("fieldset", {}, el("legend", {}, T.volume, level), volume, el("label", {}, voices, T.voices)),
      el("button", {
        className: "ghost",
        onclick: () => {
          const { felt, wood, pattern, back, face } = DEFAULTS;
          Object.assign(s, { felt, wood, pattern, back, face });
          changed();
          repaint();
        },
      }, T.reset));
    repaint();
    return panel;
  }

  onVoices: (on: boolean) => void = () => {};

  // --- Baloncuklar

  readonly bubble: ConstructorParameters<typeof TableTalk>[1] = (seat, text) => {
    this.bubbles.get(seat)?.remove();
    this.bubbles.delete(seat);
    if (text === null) return;
    const node = el("div", { className: "bubble" }, text);
    this.bubbleLayer.append(node);
    const { x, y } = this.table.bubblePoint(seat);
    const half = node.offsetWidth / 2 + 10;
    node.style.left = `${Math.min(Math.max(x, half), this.host.clientWidth - half)}px`;
    node.style.top = `${Math.max(y - 12, node.offsetHeight + 14)}px`;
    this.bubbles.set(seat, node);
  };
}
