import * as THREE from "three";
import { ItemId } from "./kantin";
import { disposeModel, makeItem, teaGlass } from "./props";

export interface Place { p: [number, number, number]; turn?: number; scale?: number }
interface Places { treat: Place; keepsakes: Partial<Record<string, Place>>; rivals: Place[]; emptyGlasses: boolean }

/** Kantinden gelenlerin masadaki yeri. Her oyun kendi boş köşelerini verir. */
export class KantinTable {
  private treat: THREE.Object3D | null = null;
  private readonly keepsakes = new Map<ItemId, THREE.Object3D>();
  private rivals: THREE.Object3D[] = [];

  /** `animate` animasyonu başlatır; işlevsiz çağrılırsa yalnızca sahneyi yeniden çizdirir. */
  constructor(private readonly scene: THREE.Scene, private readonly places: Places, private readonly animate: (tick?: (now: number) => boolean) => void) {}

  /** Tıklanınca bir lokma yenen ikram. */
  get pickable(): THREE.Object3D[] { return this.treat ? [this.treat] : []; }
  get treatPoint(): THREE.Vector3 { return new THREE.Vector3(...this.places.treat.p).setY(0.3); }

  private put(object: THREE.Object3D, place: Place): THREE.Object3D {
    object.position.set(...place.p);
    object.rotation.y = place.turn ?? 0;
    object.scale.setScalar(place.scale ?? 1);
    this.scene.add(object);
    this.animate();
    return object;
  }

  private remove(object: THREE.Object3D): void {
    this.scene.remove(object);
    disposeModel(object);
    this.animate();
  }

  /** Yeni gelen ikram masaya yukarıdan konur. */
  showTreat(id: ItemId | null, portion: number, isNew: boolean): void {
    if (this.treat) this.remove(this.treat);
    this.treat = id && this.put(makeItem(id, portion), this.places.treat);
    if (this.treat && isNew) this.drop(this.treat, 0);
  }

  showKeepsakes(ids: ItemId[]): void {
    for (const id of ids) {
      const place = this.places.keepsakes[id];
      if (place && !this.keepsakes.has(id)) this.keepsakes.set(id, this.put(makeItem(id), place));
    }
  }

  serveRivals(seats: number[]): void {
    this.rivals.forEach((r) => this.remove(r));
    this.rivals = seats.filter((s) => s > 0 && this.places.rivals[s]).map((seat, i) => {
      const tea = this.put(makeItem("tea"), this.places.rivals[seat]!);
      this.drop(tea, 250 * i);
      return tea;
    });
  }

  /** Yeni oyunda çaylar kalkar; bazı masalarda yerinde boş bardak durur. */
  clearRivals(): void {
    this.rivals.forEach((r) => this.remove(r));
    this.rivals = this.places.emptyGlasses ? this.places.rivals.slice(1).map((place) => this.put(teaGlass(0), place)) : [];
  }

  private drop(object: THREE.Object3D, delay: number): void {
    const home = object.position.y, began = performance.now() + delay;
    object.visible = false;
    this.animate((now) => {
      if (!object.parent) return false;
      const t = Math.min(1, (now - began) / 420);
      if (t < 0) return true;
      object.visible = true;
      object.position.y = home + 2.2 * (1 - t * t);
      return t < 1;
    });
  }
}
