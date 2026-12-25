import { Settings } from "./appearance";
import { BONUS, Card, chooseCard, GameEngine, HandResult, secureRandom } from "./engine";
import { sleep, TableScene } from "./scene";
import { Sound } from "./sound";
import { Sheet } from "./tableArt";
import { TableTalk } from "./talk";
import { T } from "./text";

export interface GameState {
  names: string[];
  isRunning: boolean;
  isHumanTurn: boolean;
  deckCount: number;
  target: number;
  sheet: Sheet;
  result: HandResult | null;
  winner: number | null;
}

/** Oyun akışı: kural motorunu, 3D sahneyi, sesi ve lafları birbirine bağlar. */
export class Game {
  state: GameState = {
    names: [T.you, "Kemal"], isRunning: false, isHumanTurn: false, deckCount: 52, target: 101,
    sheet: { columns: [T.you, "Kemal"], rows: [], live: null, totals: [0, 0], winner: null }, result: null, winner: null,
  };
  private engine = new GameEngine(2, 0);
  private history: number[][] = [];
  private abort = new AbortController();
  private chooseHuman: ((card: Card) => void) | null = null;
  private next: (() => void) | null = null;

  constructor(private readonly table: TableScene, private readonly sound: Sound, private readonly talk: TableTalk,
    private readonly settings: Settings, private readonly changed: () => void) {}

  private update(change: Partial<GameState>): void {
    Object.assign(this.state, change);
    this.changed();
  }

  start(players: 2 | 4): void {
    this.abort.abort(new DOMException("Yeni oyun", "AbortError"));
    this.abort = new AbortController();
    this.chooseHuman = this.next = null;
    const names = players === 2 ? [T.you, "Kemal"] : [T.you, "Elif", "Kemal", "Murat"];
    this.engine = new GameEngine(players, Math.floor(secureRandom() * players), this.settings.target);
    this.history = [];
    this.talk.start(names);
    this.table.configure(names);
    this.table.prepareHands();
    this.update({ names, isRunning: true, isHumanTurn: false, deckCount: 52, target: this.engine.target, result: null, winner: null });
    this.writeSheet();
    this.run(this.abort.signal).catch((error: unknown) => {
      if (!(error instanceof DOMException && error.name === "AbortError")) throw error;
    });
  }

  play(index: number): void {
    const card = this.table.humanCard(index);
    if (!card || !this.chooseHuman) return;
    const choose = this.chooseHuman;
    this.chooseHuman = null;
    this.update({ isHumanTurn: false });
    choose(card);
  }

  continue(): void {
    this.next?.();
    this.next = null;
  }

  /** İptal edilebilen bekleyiş: oyuncunun kararı gelene kadar durur. */
  private waitFor<R>(signal: AbortSignal, arm: (resolve: (value: R) => void) => void): Promise<R> {
    return new Promise((resolve, reject) => {
      const abort = () => reject(signal.reason);
      signal.addEventListener("abort", abort, { once: true });
      arm((value) => { signal.removeEventListener("abort", abort); resolve(value); });
    });
  }

  private readonly dealt = () => this.update({ deckCount: this.state.deckCount - 1 });

  private async run(signal: AbortSignal): Promise<void> {
    const { engine, table, sound, talk } = this;
    for (;;) {
      engine.startHand(secureRandom);
      this.writeSheet();
      this.update({ deckCount: 52 });
      sound.play("shuffle");
      talk.someone([], "handStart", { chance: 0.6, after: 0.8 });
      await table.gather([...engine.deck, ...[...engine.pile].reverse()], signal);
      await table.dealPile(engine.pile, this.dealt, signal);

      while (!engine.isHandOver) {
        if (engine.needsDeal) await table.deal(engine.dealRound(), this.dealt, signal);
        await this.turn(signal);
      }

      table.highlight(null);
      const result = engine.finishHand();
      this.history.push(result.scores.map((s) => s.total));
      if (result.leftoverOwner !== null && result.leftovers.length) {
        await sleep(0.5, signal);
        sound.play("collect");
        await table.collect(result.leftovers, result.leftoverOwner, false, signal);
      }
      this.writeSheet();
      await sleep(0.4, signal);
      const winner = engine.winner;
      this.reactToHandEnd(result, winner);
      if (winner !== null) {
        sound.play("win");
        this.update({ result, winner, isRunning: false });
        return;
      }
      const go = this.waitFor<void>(signal, (resolve) => { this.next = resolve; });
      this.update({ result });
      await go;
      this.update({ result: null });
    }
  }

  private async turn(signal: AbortSignal): Promise<void> {
    const { engine, table, sound, talk } = this;
    const player = engine.current;
    table.highlight(player);

    let card: Card;
    if (player === 0) {
      const nag = setTimeout(() => talk.someone([], "waiting"), 13_000);
      try {
        const choice = this.waitFor<Card>(signal, (resolve) => { this.chooseHuman = resolve; });
        this.update({ isHumanTurn: true });
        card = await choice;
      } finally {
        clearTimeout(nag);
      }
    } else {
      await sleep(0.65 + Math.random() * 0.55, signal);
      // Bota yalnızca kendi eli ve masada herkesin gördüğü bilgiler verilir.
      card = chooseCard(engine.hands[player]!, engine.pile.at(-1), engine.pile.length, secureRandom);
    }

    const pileIndex = engine.pile.length;
    // Yerdeki son kartı atan; pişti yenirse tüh çekecek olan odur.
    const previous = (player + engine.playerCount - 1) % engine.playerCount;
    const move = engine.play(card);
    const remaining = [...engine.hands[player]!];
    if (!move.capture) return table.throwCard(card, player, pileIndex, remaining, signal);

    if (move.capture === "normal") {
      await table.throwCard(card, player, pileIndex, remaining, signal);
      await sleep(0.45, signal);
      if (move.captured.length >= 7) {
        void talk.say(player, "tookBigPile", { chance: 0.7, after: 0.3 });
        talk.someone([player], "lostBigPile", { chance: 0.45, after: 1 });
      }
    } else {
      const big = move.capture === "jackPisti";
      await table.slam(card, player, pileIndex, remaining, big, () => {
        sound.play(big ? "bigSlam" : "slam");
        void talk.say(player, big ? "madeJackPisti" : "madePisti", { after: 0.25 });
        void talk.say(previous, "gotPisti", { after: player === 0 ? 0.35 : 1.1 });
        talk.someone([player, previous], "watchedPisti", { chance: 0.6, after: 1.7 });
      }, signal);
    }
    sound.play("collect");
    await table.collect(move.captured, player, move.capture !== "normal", signal);
    this.writeSheet();
  }

  private reactToHandEnd(result: HandResult, winner: number | null): void {
    const { talk } = this;
    if (winner !== null) {
      for (const seat of talk.seats) void talk.say(seat, seat === winner ? "wonGame" : "lostGame", { after: seat * 0.7 });
      return;
    }
    const totals = result.scores.map((s) => s.total);
    for (const seat of talk.seats) {
      if (totals[seat] === Math.max(...totals)) void talk.say(seat, "wonHand", { chance: 0.7, after: 0.4 });
      else if (totals[seat] === Math.min(...totals)) void talk.say(seat, "lostHand", { chance: 0.7, after: 1.3 });
    }
  }

  /** Kâğıttaki sayılar: biten eller, bu elde vurulan piştiler ve toplam. */
  private writeSheet(): void {
    const { engine } = this;
    const isPlaying = this.history.length < engine.handNumber;
    const live = isPlaying ? engine.pistis.map((n, i) => n * BONUS.pisti + engine.jackPistis[i]! * BONUS.jackPisti) : null;
    const sheet: Sheet = {
      columns: this.state.names, rows: [...this.history], live,
      totals: engine.totals.map((t, i) => t + (live?.[i] ?? 0)), winner: isPlaying ? null : engine.winner,
    };
    if (JSON.stringify(sheet) !== JSON.stringify(this.state.sheet)) this.table.showSheet(sheet);
    this.update({ sheet });
  }
}
