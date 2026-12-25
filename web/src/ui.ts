import { BACKS, DEFAULTS, FACES, FELTS, PATTERNS, saveSettings, Settings, WOODS } from "./appearance";
import { cardBack, cardFace } from "./cardArt";
import { FULL_DECK } from "./cards";
import { amount, el, iconButton } from "./dom";
import { Announcement, Game } from "./game";
import { ITEMS, okeyWin, pistiWin, Wallet } from "./kantin";
import { Connection, OkeyState, PistiState, State } from "./net";
import { explain, OkeyGame } from "./okeyGame";
import { pictureOf } from "./pictures";
import { PistiGame } from "./pistiGame";
import { Sound } from "./sound";
import { paper } from "./tableArt";
import { TableTalk } from "./talk";
import { CHOICES, PHRASES, T } from "./text";

/** Sayfanın sunucudan gelen bilgileri. */
export interface Page { kod: string; oyun: "pisti" | "okey"; tek: boolean; sahip: string; uye: string; kuran: boolean }
type Window = "settings" | "kantin" | "sheet" | "talk" | "leave" | "quit" | null;

/** Masanın üstündeki her şey: çubuklar, pencereler, baloncuklar. Durum değişince ilgili parça yeniden kurulur. */
export class UI {
  private readonly bubbles = new Map<number, HTMLElement>();
  private readonly bubbleLayer = el("div", { className: "bubbles" });
  private readonly icons = el("div", { className: "icons" });
  private readonly info = el("div", { className: "info" });
  private readonly bar = el("header", { className: "bar" }, this.icons, this.info);
  private readonly status = el("div", { className: "status" });
  private readonly toasts = el("div", { className: "toasts" });
  private readonly banner = el("div", { className: "banner-layer" });
  private readonly actions = el("div", { className: "actions" });
  private readonly sides = el("div", { className: "sides" });
  private readonly offline = el("p", { className: "offline", hidden: true }, T.offline);
  private readonly overlay = el("div", { className: "overlay" });
  private readonly purse = el("button", { className: "purse", onclick: () => this.open("kantin") });
  private window: Window = null;
  private needsName: string | null | false = false;
  private closedText: string | null = null;
  private keys: Record<string, string> = {};
  private toastTimer = 0;
  private bannerTimer = 0;
  game: Game | null = null;
  talk!: TableTalk;
  link!: Connection;

  constructor(root: HTMLElement, private readonly host: HTMLElement, private readonly page: Page, private readonly sound: Sound, private readonly settings: Settings, private readonly wallet: Wallet) {
    this.status.setAttribute("role", "status");
    this.toasts.setAttribute("role", "alert");
    this.offline.setAttribute("role", "status");
    this.purse.setAttribute("aria-label", T.kantin);
    this.icons.append(iconButton("menu", T.leave, () => this.open("leave")), iconButton("gear", T.customize, () => this.open("settings")));
    if (!page.tek) this.icons.append(iconButton("talk", T.talk, () => this.open("talk")));
    if (document.fullscreenEnabled && matchMedia("(pointer: coarse)").matches) this.icons.append(iconButton("full", T.fullscreen, () => void this.goFull()));
    this.icons.append(this.purse);
    root.append(this.bubbleLayer, this.bar, this.sides, this.status, this.actions, this.toasts, this.banner, el("p", { className: "rotate" }, T.rotate), this.offline, this.overlay);

    addEventListener("pointerdown", () => sound.unlock(), { capture: true });
    addEventListener("keydown", (e) => { sound.unlock(); if (e.key === "Escape" && this.window) this.open(null); });
    addEventListener("resize", () => this.placeSides());
    setInterval(() => this.showStatus(), 500);
    this.listen();
  }

  private async goFull(): Promise<void> {
    if (document.fullscreenElement) return document.exitFullscreen();
    await document.documentElement.requestFullscreen();
    const orientation = screen.orientation as ScreenOrientation & { lock?(to: string): Promise<void> };
    await orientation.lock?.("landscape").catch(() => {}); // iPhone desteklemez; telefonu elle çevirmek yeter
  }

  /** Masaya dokunma ve taş sürükleme. */
  private listen(): void {
    const { host } = this;
    host.addEventListener("pointerdown", (e) => {
      if (!this.isAtTable || !(this.game instanceof OkeyGame)) return;
      host.setPointerCapture(e.pointerId);
      this.game.pointerDown(e.clientX, e.clientY);
    });
    host.addEventListener("pointermove", (e) => {
      const { game } = this;
      if (!this.isAtTable || !game) { host.style.cursor = ""; return; }
      if (game instanceof PistiGame && e.pointerType !== "mouse") return;
      const isActive = game instanceof OkeyGame ? game.pointerMove(e.clientX, e.clientY) : (game as PistiGame).point(e.clientX, e.clientY);
      host.style.cursor = isActive ? "pointer" : "";
    });
    host.addEventListener("pointerup", (e) => {
      if (this.isAtTable && this.game instanceof OkeyGame && this.game.pointerUp(e.clientX, e.clientY)) this.open("sheet");
    });
    host.addEventListener("pointercancel", () => { if (this.game instanceof OkeyGame) this.game.pointerCancel(); });
    host.addEventListener("click", (e) => {
      if (this.isAtTable && this.game instanceof PistiGame && this.game.click(e.clientX, e.clientY)) this.open("sheet");
    });
  }

  // --- Dışarıdan gelenler

  askName(message: string | null): void { this.needsName = message; this.refresh(); }
  closed(message: string): void { this.closedText = message; this.refresh(); }
  linked(isUp: boolean): void { this.offline.hidden = isUp; }

  toast(text: string): void {
    this.toasts.replaceChildren(el("p", {}, text));
    clearTimeout(this.toastTimer);
    this.toastTimer = window.setTimeout(() => this.toasts.replaceChildren(), 1800 + text.length * 35);
  }

  announce(a: Announcement): void {
    this.banner.replaceChildren(el("div", { className: `banner ${a.tone}` }, el("strong", {}, a.title), el("span", {}, a.detail)));
    clearTimeout(this.bannerTimer);
    this.bannerTimer = window.setTimeout(() => this.banner.replaceChildren(), 2100);
  }

  readonly bubble: ConstructorParameters<typeof TableTalk>[1] = (seat, text) => {
    this.bubbles.get(seat)?.remove();
    this.bubbles.delete(seat);
    if (text === null || !this.game) return;
    const node = el("div", { className: "bubble" }, text);
    this.bubbleLayer.append(node);
    const { x, y } = this.game.stage.bubblePoint(seat), half = node.offsetWidth / 2 + 10;
    node.style.left = `${Math.min(Math.max(x, half), this.host.clientWidth - half)}px`;
    node.style.top = `${Math.max(y - 12, node.offsetHeight + 14)}px`;
    this.bubbles.set(seat, node);
  };

  // --- Durum

  private get state(): State | null { return this.game?.state ?? null; }
  /** Masa görünüyor ve üstünde açık pencere yok. */
  get isAtTable(): boolean { return this.view === "" || this.view === "talk"; }
  private get view(): string {
    if (this.closedText) return "closed";
    if (this.needsName !== false) return "name";
    if (!this.state) return "loading";
    if (this.window) return this.window;
    return this.state.evre === "lobi" ? "lobby" : this.state.evre === "oyun" ? "" : "result";
  }

  private open(what: Window): void {
    this.window = this.window === what ? null : what;
    if (what === "kantin" && this.game) this.game.desk.message = T.kantinHello;
    this.refresh();
  }

  /** Parçayı yalnızca içeriği değişince yeniden kurar; odak ve kaydırma kaybolmaz. */
  private update(part: string, key: string, build: () => void): void {
    if (this.keys[part] === key) return;
    this.keys[part] = key;
    const focused = (document.activeElement as HTMLElement | null)?.dataset.key;
    build();
    if (focused) document.querySelector<HTMLElement>(`[data-key="${CSS.escape(focused)}"]`)?.focus({ preventScroll: true });
  }

  refresh(): void {
    const s = this.state, view = this.view, inGame = s?.evre === "oyun";
    this.bar.hidden = !s || view === "closed" || view === "name";
    this.bubbleLayer.hidden = !inGame || !(this.isAtTable || view === "kantin");
    this.update("purse", String(this.wallet.balance), () => this.purse.replaceChildren(amount(this.wallet.balance), T.kantin));
    if (this.game) this.showInfo(this.game);
    this.showStatus();
    this.showActions();
    this.update("overlay", view + this.overlayKey(view), () => {
      const scroll = this.overlay.firstElementChild?.scrollTop ?? 0, wasSame = this.overlay.dataset.view === view;
      this.overlay.className = `overlay v-${view}${wasSame ? " still" : ""}`;
      this.overlay.dataset.view = view;
      this.overlay.onclick = ["settings", "kantin", "sheet", "talk", "leave", "quit"].includes(view) ? (e) => { if (e.target === this.overlay) this.open(null); } : null;
      const content = this.content(view);
      this.overlay.replaceChildren(...(content ? [content] : []));
      if (wasSame && content) content.scrollTop = scroll;
    });
  }

  private overlayKey(view: string): string {
    const s = this.state;
    switch (view) {
      case "name": return String(this.needsName);
      case "lobby": return JSON.stringify([s!.koltuklar, s!.ayar, s!.sahip]);
      case "result": return JSON.stringify([s!.no, s!.koltuklar, s!.sahip, this.game!.reward]);
      case "sheet": return JSON.stringify(this.game!.sheet);
      case "kantin": return JSON.stringify([this.wallet.balance, this.game!.desk.message, ITEMS.map((i) => this.game!.desk.obstacle(i))]);
      case "leave": return JSON.stringify([s!.evre, s!.sahip]);
      default: return "";
    }
  }

  private content(view: string): HTMLElement | null {
    switch (view) {
      case "closed": return this.box("notice", el("h2", {}, this.closedText!), this.home());
      case "name": return this.nameForm();
      case "lobby": return this.lobby(this.state!);
      case "result": return this.result(this.game!);
      case "sheet": return el("section", { className: "sheet-box" }, this.sheetCanvas(this.game!), el("button", { className: "gold", onclick: () => this.open(null) }, T.closeSheet));
      case "settings": return this.settingsPanel();
      case "kantin": return this.kantin(this.game!);
      case "talk": return this.phrases();
      case "leave": return this.leaveBox(this.state!);
      case "quit": return this.confirm(T.quitGame, T.confirmQuit, () => { this.window = null; void this.link.send("lobi"); });
      default: return null;
    }
  }

  private box(className: string, ...children: Parameters<typeof el>[2][]): HTMLElement { return el("section", { className: `box ${className}` }, ...children); }
  private home(): HTMLElement { return el("a", { className: "gold", href: "/kiraathane" }, T.goHome); }

  // --- Oyun sırasında

  private showInfo(game: Game): void {
    const { state: s } = game, m = s.m;
    this.info.hidden = !m;
    if (!m) return;
    const rows = s.oyun === "pisti" ? [T.deck((m as PistiState["m"])!.deste), T.playingTo(s.ayar.hedef)]
      : ((o) => [T.hand(o.el_no, o.el_sayisi), T.stock(o.deste), ...(o.katlama ? [T.bar(o.baraj, o.cift_baraj)] : [])])((m as OkeyState["m"])!);
    this.update("info", rows.join("|"), () => this.info.replaceChildren(...rows.map((r) => el("span", {}, r))));
  }

  /** Sıra kimde, kaç saniyesi kaldı; süre kaçınca elini geri alma düğmesi. */
  private showStatus(): void {
    const { game } = this, s = this.state;
    if (!game || !s?.m || s.evre !== "oyun" || !this.isAtTable) { this.update("status", "", () => this.status.replaceChildren()); return; }
    const isDealing = game instanceof OkeyGame && game.isDealing, seat = s.m.sira;
    const seconds = game.deadline === null ? null : Math.max(0, Math.ceil((game.deadline - performance.now()) / 1000));
    let text = "";
    if (s.koltuklar[0]!.uzak) text = T.botPlays;
    else if (game.isMyTurn) text = s.oyun === "pisti" ? T.pickCard : s.m.evre === "cek" ? T.drawTile : T.throwTile;
    else if (seat && !isDealing && !s.koltuklar[seat]!.bot) text = T.turnOf(s.koltuklar[seat]!.ad);
    const limit = s.oyun === "pisti" ? 20 : 40, shown = text && seconds !== null && seconds <= limit && !s.koltuklar[0]!.uzak ? seconds : null;
    this.update("status", `${text}|${shown}`, () => {
      this.status.className = `status${s.oyun === "pisti" ? " low" : ""}${game.isMyTurn ? " mine" : ""}${shown !== null && shown <= 8 ? " late" : ""}`;
      this.status.replaceChildren(...(text ? [el("p", {}, text, shown !== null && el("b", {}, String(shown)))] : []));
      if (text === T.botPlays) this.status.append(el("button", { className: "gold", onclick: () => void this.link.send("buradayim") }, T.here));
    });
  }

  private showActions(): void {
    const { game } = this;
    if (!(game instanceof OkeyGame) || game.state.evre !== "oyun" || !this.isAtTable || !game.state.m || game.isDealing) {
      this.update("actions", "", () => this.actions.replaceChildren());
      this.update("sides", "", () => this.sides.replaceChildren());
      return;
    }
    const m = game.state.m, open = game.openKind, on = game.canPlay;
    const parts = [open, on, game.canReturn, game.selected !== null, game.workTarget !== null, game.canAutoWork, game.isAssisted, game.seriesPoints, game.pairs.length, m.baraj, m.cift_baraj, game.left];
    this.update("actions", JSON.stringify(parts), () => {
      const button = (key: string, title: string, isOn: boolean, run: () => void) => el("button", { className: "gold", key, disabled: !isOn, onclick: run }, title);
      const isReady = !open && (game.seriesPoints >= m.baraj || game.pairs.length >= m.cift_baraj);
      this.actions.replaceChildren(...[
        game.isAssisted && el("p", { className: isReady ? "counter ready" : "counter" }, ...(open ? [`Elde ${game.left} kaldı`]
          : [el("b", {}, `${game.seriesPoints}/${m.baraj}`), el("small", {}, `Çift ${game.pairs.length}/${m.cift_baraj}`)])),
        open !== "cift" && button("seri", open ? T.lay.seri : T.open.seri, on, () => game.lay("seri")),
        open !== "seri" && button("cift", open ? T.lay.cift : T.open.cift, on, () => game.lay("cift")),
        // Uyan bir taş seçiliyse yalnızca onu, seçili değilse işleklerin hepsini işler.
        game.isAssisted && open && (game.workTarget !== null ? button("isle", T.work, true, () => game.work()) : button("isle", T.autoWork, game.canAutoWork, () => void game.autoWork())),
        game.canReturn && button("geri", T.giveBack, true, () => game.giveBack()),
        button("at", T.throw, on && game.selected !== null, () => game.discard()),
      ].filter((n) => n !== false && n !== null));
    });
    this.update("sides", String(game.isAssisted), () => {
      this.sides.replaceChildren(...(game.isAssisted ? [el("button", { onclick: () => game.sort("seri") }, T.sortSeries), el("button", { onclick: () => game.sort("cift") }, T.sortPairs)] : []));
      this.placeSides();
    });
  }

  /** Dizme düğmeleri ıstakanın iki yanında durur. */
  private placeSides(): void {
    if (!(this.game instanceof OkeyGame)) return;
    const { stage } = this.game;
    [...this.sides.children].forEach((node, i) => {
      const { x, y } = (stage as unknown as { rackSide(isLeft: boolean): { x: number; y: number } }).rackSide(i === 0);
      (node as HTMLElement).style.left = `${Math.min(Math.max(x, 27), this.host.clientWidth - 27)}px`;
      (node as HTMLElement).style.top = `${y}px`;
    });
  }

  private phrases(): HTMLElement {
    return el("section", { className: "phrases" }, ...PHRASES.map((text, i) => el("button", {
      onclick: async () => {
        this.open(null);
        const reply = await this.link.send("laf", { i });
        if (reply.hata) this.toast(reply.hata);
      },
    }, text)));
  }

  // --- Oda

  /** Daha önce kullanılan ad ya da üyenin adı. */
  get savedName(): string { try { return localStorage.getItem("parti:ad") || this.page.uye; } catch { return this.page.uye; } }

  private nameForm(): HTMLElement {
    const input = el("input", { value: this.savedName, maxLength: 14, placeholder: T.namePlaceholder, required: true });
    input.setAttribute("autocomplete", "nickname");
    const form = el("form", {
      className: "box name-form",
      onsubmit: (e: SubmitEvent) => {
        e.preventDefault();
        const name = input.value.trim();
        if (!name) return;
        this.sit(name);
      },
    }, el("h2", {}, T.nameTitle(this.page.sahip)), el("p", {}, this.page.oyun === "pisti" ? T.pisti : T.okey),
    typeof this.needsName === "string" && el("p", { className: "error" }, this.needsName),
    el("label", {}, el("span", {}, T.name), input), el("button", { className: "gold", type: "submit" }, T.sit));
    setTimeout(() => input.focus());
    return form;
  }

  sit(name: string): void {
    if (!this.page.tek) try { localStorage.setItem("parti:ad", name); } catch { /* bir dahaki sefere yeniden sorulur */ }
    this.needsName = false;
    this.link.setName(name);
    this.refresh();
  }

  private get url(): string { return `${location.origin}/kiraathane/${this.page.kod}`; }

  private lobby(s: State): HTMLElement {
    const send = (t: string, data?: Record<string, unknown>) => void this.link.send(t, data).then((r) => { if (r.hata) this.toast(r.hata); });
    const names = s.koltuklar.map((k, i) => (i ? k.ad : T.you));
    const host = s.koltuklar.find((k) => k.sahip)?.ad ?? "";
    const chips = (key: string, title: string, options: { value: unknown; title: string }[], current: unknown, detail: string, choose: (value: unknown) => void) =>
      el("fieldset", { disabled: !s.sahip }, el("legend", {}, title), el("div", { className: "chips" }, ...options.map((o) => {
        const chip = el("button", { className: "chip", key: `${key}:${String(o.value)}`, onclick: () => choose(o.value) }, o.title);
        chip.setAttribute("aria-pressed", String(o.value === current));
        return chip;
      })), el("small", {}, detail));
    const ayar = s.ayar as Record<string, number | boolean>;
    const prize = s.oyun === "pisti" ? pistiWin(s.ayar.hedef, s.ayar.kisi) : okeyWin(s.ayar.el);

    return this.box(s.tek ? "lobby solo" : "lobby",
      el("header", {}, el("h1", {}, s.oyun === "pisti" ? T.pisti : T.okey), el("p", { className: "prize" }, amount(T.prize(prize)))),
      !s.tek && el("div", { className: "social" }, this.invite(s),
        el("h2", {}, T.seats),
        el("ul", { className: "seats" }, ...[...s.koltuklar].sort((a, b) => a.yer - b.yer).map((k) => {
          const isMe = k === s.koltuklar[0];
          return el("li", { className: k.bot ? "bot" : k.bagli ? "" : "gone" }, el("i", { ariaHidden: "true" }, k.ad.slice(0, 1).toLocaleUpperCase("tr")),
            el("span", {}, isMe ? `${k.ad} (${T.you.toLocaleLowerCase("tr")})` : k.ad, el("small", {}, k.bot ? T.empty : !k.bagli ? T.away : k.sahip ? T.host : "")),
            s.koltuklar.length > 2 && !isMe && (k.bot || s.sahip) && el("button", { className: "link", key: `otur:${k.yer}`, onclick: () => send("otur", { yer: k.yer }) }, k.bot ? T.moveHere : T.swapSeat),
            !isMe && !k.bot && s.sahip && el("button", { className: "link", key: `kaldir:${k.yer}`, onclick: () => send("cikar", { yer: k.yer }) }, T.kick));
        }))),
      el("div", { className: "rules" },
        !s.tek && chips("oyun", "Ne oynayalım?", [{ value: "pisti", title: T.pisti }, { value: "okey", title: T.okey }], s.oyun, "", (value) => send("ayar", { ad: "oyun", deger: value })),
        ...CHOICES[s.oyun].map((c) => chips(c.key, c.title, c.options, ayar[c.key], c.detail(ayar[c.key]!, names), (value) => send("ayar", { ad: c.key, deger: value })))),
      el("footer", {},
        el("button", { className: "ghost", onclick: () => this.leave() }, T.leave),
        el("button", { className: "ghost", onclick: () => this.open("settings") }, T.customize),
        s.sahip ? el("button", { className: "gold big", key: "basla", onclick: () => send("basla") }, s.tek ? T.sit : T.start) : el("p", {}, T.waitHost(host))));
  }

  private invite(s: State): HTMLElement {
    const text = T.shareText(s.oyun === "pisti" ? T.pisti : T.okey);
    const copy = el("button", {
      className: "gold", key: "kopyala",
      onclick: async () => {
        try { await navigator.clipboard.writeText(this.url); } catch { prompt(T.copy, this.url); return; }
        copy.textContent = T.copied;
        setTimeout(() => { copy.textContent = T.copy; }, 1600);
      },
    }, T.copy);
    return el("div", { className: "invite" },
      el("p", {}, el("small", {}, T.code), el("strong", {}, `${s.kod.slice(0, 2)} ${s.kod.slice(2)}`)),
      el("div", { className: "row" }, copy,
        el("a", { className: "gold wa", href: `https://wa.me/?text=${encodeURIComponent(`${text} ${this.url}`)}`, target: "_blank", rel: "noopener" }, T.whatsapp),
        "share" in navigator && matchMedia("(pointer: coarse)").matches && el("button", { className: "ghost", onclick: () => void navigator.share({ text, url: this.url }).catch(() => {}) }, T.share)));
  }

  private leaveBox(s: State): HTMLElement {
    if (s.evre === "lobi") return this.confirm(T.leave, "", () => this.leave());
    return this.box("notice", el("h2", {}, T.leave), !s.tek && el("p", {}, T.confirmLeave),
      el("div", { className: "row" }, el("button", { className: "gold", onclick: () => this.open(null) }, T.backToTable),
        s.sahip && el("button", { className: "ghost", onclick: () => this.open("quit") }, T.quitGame), el("button", { className: "ghost", onclick: () => this.leave() }, T.leave)));
  }

  private confirm(title: string, detail: string, yes: () => void): HTMLElement {
    return this.box("notice", el("h2", {}, title), detail && el("p", {}, detail),
      el("div", { className: "row" }, el("button", { className: "ghost", onclick: () => this.open(null) }, T.no), el("button", { className: "gold", onclick: yes }, T.yes)));
  }

  private async leave(): Promise<void> {
    await this.link.leave();
    location.href = "/kiraathane";
  }

  // --- Yazboz ve sonuç

  private sheetCanvas(game: Game): HTMLCanvasElement {
    const { sheet } = game, canvas = paper(sheet);
    canvas.className = "paper";
    canvas.setAttribute("role", "img");
    canvas.setAttribute("aria-label", `${T.sheet}. ${sheet.columns.map((c, i) => `${c}: ${sheet.totals[i]}`).join(", ")}`);
    return canvas;
  }

  private result(game: Game): HTMLElement {
    const s = game.state, names = game.names;
    let title: string, rows: { value: number; text: string; isGood: boolean }[];
    if (s.oyun === "pisti") {
      const m = s.m!, best = Math.max(...m.sonuc!.map((x) => x.toplam));
      title = s.evre !== "son" ? T.handOver : m.kazanan[0] === 0 ? T.youWon : T.won(names[m.kazanan[0]!]!);
      rows = m.sonuc!.map((x) => ({ value: x.toplam, text: T.detail(x), isGood: x.toplam === best }));
    } else {
      const m = s.m!, side = (x: number[]) => x.map((i) => names[i]).join(" ve ");
      title = s.evre !== "son" ? (m.biten === null ? T.tilesOut : `${m.el_no}. el bitti`) : m.onde.length > 1 ? T.tie(m.onde.map(side).join(", "))
        : m.onde[0]!.includes(0) ? (m.esli ? T.teamWon : T.youWon) : T.won(side(m.onde[0]!));
      rows = m.sonuc!.map((x) => ({ value: x.toplam, text: explain(m, x), isGood: x.toplam < 0 }));
    }
    const people = s.koltuklar.filter((k) => !k.bot && k.bagli && !k.uzak), ready = people.filter((k) => k.hazir).length;
    const host = s.koltuklar.find((k) => k.sahip)?.ad ?? "";
    let next: HTMLElement;
    if (s.evre === "elsonu") {
      next = s.koltuklar[0]!.hazir ? el("p", { className: "waiting" }, T.waitingOthers(ready, people.length))
        : el("button", { className: "gold", key: "devam", onclick: () => void this.link.send("devam") }, T.nextHand);
    } else if (s.sahip) {
      next = el("div", { className: "row" }, el("button", { className: "ghost", onclick: () => void this.link.send("lobi") }, T.menu),
        el("button", { className: "gold", key: "yeni", onclick: () => void this.link.send("basla") }, T.newGame));
    } else next = el("p", { className: "waiting" }, T.hostStarts(host));
    const report = el("div", { className: "report" }, el("h2", {}, title),
      ...rows.map((r, i) => el("div", { className: r.isGood ? "entry best" : "entry" }, el("b", {}, names[i]!), el("b", { className: "value" }, r.value > 0 ? `+${r.value}` : String(r.value)), el("small", {}, r.text))),
      game.reward && el("div", { className: "reward" }, ...game.reward.parts.map((p) => el("p", {}, p.title, amount(`+${p.amount}`))), el("button", { className: "link", onclick: () => this.open("kantin") }, T.toKantin)),
      next);
    return el("section", { className: "sheet-box" }, this.sheetCanvas(game), report);
  }

  // --- Kantin

  private kantin(game: Game): HTMLElement {
    const { desk } = game;
    const section = (title: string, items: typeof ITEMS) => [el("h3", {}, title), el("div", { className: "shelf" }, ...items.map((what) => {
      const isOwned = this.wallet.keepsakes.includes(what.id);
      const cell = el("button", { key: what.id, className: desk.obstacle(what) ? "cell off" : "cell", onclick: async () => { await desk.order(what); this.refresh(); } },
        pictureOf(what.id), el("b", {}, what.title), el("small", {}, what.detail), isOwned ? el("span", { className: "owned" }, T.owned) : amount(what.price));
      cell.setAttribute("aria-label", `${what.title}, ${isOwned ? T.owned : `${what.price} ${T.coins}`}`);
      return cell;
    }))];
    const message = el("p", { className: "tea-man" }, `“${desk.message}”`);
    message.setAttribute("role", "status");
    return this.box("kantin", el("header", {}, el("div", {}, el("h2", {}, T.kantin), message), amount(this.wallet.balance), el("button", { className: "gold", key: "kapat", onclick: () => this.open(null) }, T.closeSheet)),
      ...section(T.fromStove, ITEMS.filter((i) => i.kind !== "keepsake")), ...section(T.forTable, ITEMS.filter((i) => i.kind === "keepsake")));
  }

  // --- Ayarlar

  private settingsPanel(): HTMLElement {
    const s = this.settings, paints: (() => void)[] = [], repaint = () => paints.forEach((p) => p());
    const changed = () => { this.game?.stage.apply(s); saveSettings(s); };
    const section = (title: string, options: readonly { id: string; title: string; hex?: number }[], key: "felt" | "wood" | "pattern" | "back" | "face", picture?: (id: string) => HTMLCanvasElement) => {
      const value = el("span"), row = el("div", { className: "swatches" });
      paints.push(() => {
        value.textContent = options.find((o) => o.id === s[key])!.title;
        row.replaceChildren(...options.map((o) => {
          const b = el("button", { className: picture ? "thumb" : "swatch", title: o.title, onclick: () => { (s[key] as string) = o.id; changed(); repaint(); } });
          b.setAttribute("aria-label", o.title);
          b.setAttribute("aria-pressed", String(o.id === s[key]));
          if (picture) b.append(picture(o.id));
          else b.style.setProperty("--c", `#${o.hex!.toString(16).padStart(6, "0")}`);
          return b;
        }));
      });
      return el("fieldset", {}, el("legend", {}, title, value), row);
    };
    const seven = FULL_DECK.find((c) => c.suit === 1 && c.rank === 7)!;
    const level = el("span"), volume = el("input", { type: "range", min: "0", max: "100", value: String(Math.round(s.volume * 100)) });
    volume.setAttribute("aria-label", T.volume);
    const showLevel = () => { level.textContent = s.volume === 0 ? T.muted : `%${Math.round(s.volume * 100)}`; };
    volume.oninput = () => { s.volume = Number(volume.value) / 100; this.sound.setVolume(s.volume); showLevel(); };
    volume.onchange = () => { if (this.page.oyun === "okey") this.sound.tileRow(); else this.sound.play("collect"); saveSettings(s); };
    const check = (key: "voices" | "argo" | "kufur", title: string) => {
      const box = el("input", { type: "checkbox", checked: s[key] });
      box.onchange = () => { s[key] = box.checked; this.talk.voicesOn = s.voices; this.talk.argoOn = s.argo; this.talk.swearingOn = s.kufur; saveSettings(s); };
      return el("label", {}, box, title);
    };
    showLevel();
    const cards = this.page.oyun === "pisti" ? [
      section(T.pattern, PATTERNS, "pattern", (id) => cardBack(id as Settings["pattern"], s.back, 0.2)),
      section(T.back, BACKS, "back"), section(T.face, FACES, "face", (id) => cardFace(seven, id as Settings["face"], 0.2))] : [];
    const panel = el("section", { className: "panel" },
      el("div", { className: "panel-head" }, el("h2", {}, T.customize), el("button", { className: "gold", onclick: () => this.open(null) }, T.done)),
      section(T.felt, FELTS, "felt"), section(T.wood, WOODS, "wood"), ...cards,
      el("fieldset", {}, el("legend", {}, T.volume, level), volume, check("voices", T.voices), check("argo", T.argo), check("kufur", T.kufur)),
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
}
