import * as THREE from "three";
import { Settings } from "./appearance";
import { KantinTable, Place } from "./kantinTable";
import { environment, felt, nameplate, paper, PAPER_H, PAPER_W, Sheet, softDot, wood } from "./tableArt";

/** Bir kartın veya taşın masadaki hedef konumu, yönü ve ölçeği. */
export interface Slot { p: THREE.Vector3; q: THREE.Quaternion; s?: number }
interface Flight { from: Required<Slot> | null; to: Slot; start: number; duration: number; lift: number }

export const FOV = 42;
export const X = new THREE.Vector3(1, 0, 0), Y = new THREE.Vector3(0, 1, 0), Z = new THREE.Vector3(0, 0, 1);
export const v = (x: number, y: number, z: number) => new THREE.Vector3(x, y, z);
export const turnY = (a: number) => new THREE.Quaternion().setFromAxisAngle(Y, a);
export const turnX = (a: number) => new THREE.Quaternion().setFromAxisAngle(X, a);
export const turnZ = (a: number) => new THREE.Quaternion().setFromAxisAngle(Z, a);
/** Masaya yatırılmış kart/taş: yüzü açık veya kapalı. */
export const flat = (faceUp: boolean, yaw = 0) => {
  const q = turnY(yaw).multiply(turnX(-Math.PI / 2));
  return faceUp ? q : q.multiply(turnY(Math.PI));
};
export const range = (a: number, b: number) => a + Math.random() * (b - a);

/** Masa kapanınca veya baştan eşitlenince bekleyen animasyonları durduran bekleme. */
export function sleep(seconds: number, signal: AbortSignal): Promise<void> {
  return new Promise((resolve, reject) => {
    if (signal.aborted) return reject(signal.reason);
    const stop = () => { clearTimeout(timer); reject(signal.reason); };
    const timer = setTimeout(() => { signal.removeEventListener("abort", stop); resolve(); }, seconds * 1000);
    signal.addEventListener("abort", stop, { once: true });
  });
}

export interface Layout {
  half: { x: number; z: number };
  home: THREE.Vector3;
  look: THREE.Vector3;
  /** Bundan dar ekranda masanın iki yanı kesilmesin diye görüş açısı yatayda sabitlenir. */
  narrowest: number;
  paper: THREE.Vector3;
  pencil: THREE.Vector3;
  treat: Place;
  keepsakes: Partial<Record<string, Place>>;
  rivals: Place[];
  emptyGlasses: boolean;
}

const RAIL = 0.75;

/** İki oyunun ortak 3D parçaları: ışık, masa, yazboz, kantin eşyaları, uçuşlar ve işaretçi. */
export abstract class Stage {
  protected readonly renderer: THREE.WebGLRenderer;
  protected readonly scene = new THREE.Scene();
  protected readonly camera = new THREE.PerspectiveCamera(FOV, 1, 0.5, 60);
  protected readonly feltMaterial = new THREE.MeshStandardMaterial({ roughness: 1 });
  protected readonly woodMaterial = new THREE.MeshStandardMaterial({ roughness: 0.34 });
  private readonly paperMaterial = new THREE.MeshStandardMaterial({ roughness: 0.95, color: 0xe0e0e0 });
  protected readonly paperMesh: THREE.Mesh;
  protected readonly flights = new Map<THREE.Object3D, Flight>();
  protected readonly ticks = new Set<(now: number) => boolean>();
  protected readonly raycaster = new THREE.Raycaster();
  protected plates: (THREE.Mesh | null)[] = [];
  protected readonly isPhone = Math.min(screen.width, screen.height) < 600;
  readonly kantin: KantinTable;
  /** Hareket yokken yeniden çizilmez; tek seferlik değişiklikler bunu işaretler. */
  protected dirty = true;

  constructor(readonly host: HTMLElement, protected settings: Settings, protected readonly layout: Layout) {
    this.renderer = new THREE.WebGLRenderer({ antialias: true, alpha: true, powerPreference: "high-performance" });
    this.renderer.setPixelRatio(Math.min(devicePixelRatio, this.isPhone ? 1.75 : 2));
    this.renderer.shadowMap.enabled = true;
    this.renderer.shadowMap.type = THREE.PCFShadowMap;
    host.append(this.renderer.domElement);
    this.camera.position.copy(layout.home);
    this.camera.lookAt(layout.look);
    this.scene.environment = roomLight(this.renderer);
    this.scene.environmentIntensity = 0.62;
    this.addLights();
    this.addTable();
    this.paperMesh = this.addPaper();
    this.kantin = new KantinTable(this.scene, layout, (tick) => { if (tick) this.ticks.add(tick); this.dirty = true; });
    this.setMap(this.feltMaterial, this.texture(felt(settings.felt)));
    this.setMap(this.woodMaterial, this.texture(wood(settings.wood), true));
  }

  /** Alt sınıf kurulumunu bitirince çizim başlar. */
  protected begin(): void {
    new ResizeObserver(() => this.resize()).observe(this.host);
    this.resize();
    this.renderer.setAnimationLoop(() => this.frame(performance.now()));
  }

  // --- Kurulum

  protected texture(canvas: HTMLCanvasElement, repeat = false): THREE.CanvasTexture {
    const t = new THREE.CanvasTexture(canvas);
    t.colorSpace = THREE.SRGBColorSpace;
    t.anisotropy = Math.min(this.isPhone ? 8 : 16, this.renderer.capabilities.getMaxAnisotropy());
    if (repeat) t.wrapS = t.wrapT = THREE.RepeatWrapping;
    return t;
  }

  protected setMap(material: THREE.MeshStandardMaterial, texture: THREE.Texture): void {
    material.map?.dispose();
    material.map = texture;
    material.needsUpdate = true;
    this.dirty = true;
  }

  private addLights(): void {
    const key = new THREE.SpotLight(0xfff2db, 2.45, 0, 0.75, 0.9, 0);
    key.position.set(-3.2, 11.5, 2.2);
    key.castShadow = true;
    key.shadow.mapSize.setScalar(this.isPhone ? 1024 : 2048);
    key.shadow.radius = 4;
    key.shadow.bias = -0.0006;
    key.shadow.normalBias = 0.012;
    key.shadow.camera.near = 3;
    key.shadow.camera.far = 25;
    const fill = new THREE.DirectionalLight(0xf2f0ff, 1.05);
    fill.position.set(4, 7, 10);
    this.scene.add(key, key.target, fill);
  }

  private addTable(): void {
    const { half } = this.layout;
    const shape = roundedShape(half.x + 0.1, half.z + 0.1, 1);
    const top = new THREE.ShapeGeometry(shape, 16);
    planarUV(top, (half.x + 0.1) * 2, (half.z + 0.1) * 2);
    const feltMesh = new THREE.Mesh(top, this.feltMaterial);
    feltMesh.rotation.x = -Math.PI / 2;
    feltMesh.receiveShadow = true;

    const ring = roundedShape(half.x + RAIL, half.z + RAIL, 1.65);
    ring.holes.push(roundedShape(half.x, half.z, 0.95));
    const bevel = 0.13;
    const frame = new THREE.ExtrudeGeometry(ring, {
      depth: 0.75 - 2 * bevel, bevelEnabled: true, bevelThickness: bevel, bevelSize: bevel, bevelOffset: -bevel, bevelSegments: 5, curveSegments: 20,
    });
    // Damarlar her kenarda kenar boyunca aksın: üçgenin ortasına göre yön seçilir.
    const pos = frame.getAttribute("position"), uv = frame.getAttribute("uv");
    for (let i = 0; i < pos.count; i += 3) {
      const cx = (pos.getX(i) + pos.getX(i + 1) + pos.getX(i + 2)) / 3, cy = (pos.getY(i) + pos.getY(i + 1) + pos.getY(i + 2)) / 3;
      const isSide = Math.abs(cx) - half.x > Math.abs(cy) - half.z;
      for (let j = i; j < i + 3; j++) {
        const along = isSide ? pos.getY(j) : pos.getX(j), across = isSide ? pos.getX(j) : pos.getY(j);
        uv.setXY(j, along * 0.16, (across + pos.getZ(j)) * 0.42);
      }
    }
    const frameMesh = new THREE.Mesh(frame, this.woodMaterial);
    frameMesh.rotation.x = -Math.PI / 2;
    frameMesh.position.y = 0.235 - 0.75 + bevel;
    frameMesh.castShadow = frameMesh.receiveShadow = true;
    this.scene.add(feltMesh, frameMesh);
  }

  private addPaper(): THREE.Mesh {
    const mesh = new THREE.Mesh(new THREE.PlaneGeometry(1.45, (1.45 * PAPER_H) / PAPER_W), this.paperMaterial);
    mesh.position.copy(this.layout.paper);
    mesh.quaternion.copy(flat(true, 0.1));
    mesh.receiveShadow = true;
    const pencil = new THREE.Group();
    const part = (g: THREE.BufferGeometry, color: number, x: number) => {
      const m = new THREE.Mesh(g, new THREE.MeshStandardMaterial({ color, roughness: 0.5 }));
      m.rotation.z = -Math.PI / 2;
      m.position.set(x, 0.045, 0);
      m.castShadow = true;
      pencil.add(m);
    };
    part(new THREE.CylinderGeometry(0.04, 0.04, 0.95, 12), 0xd9a21b, 0);
    part(new THREE.CylinderGeometry(0.008, 0.04, 0.14, 12), 0xe8cfa0, 0.545);
    part(new THREE.CylinderGeometry(0, 0.014, 0.05, 8), 0x222222, 0.6);
    part(new THREE.CylinderGeometry(0.041, 0.041, 0.08, 12), 0xc0503c, -0.51);
    pencil.position.copy(this.layout.pencil);
    pencil.rotation.y = 1.35;
    this.scene.add(mesh, pencil);
    return mesh;
  }

  protected makePlate(name: string): THREE.Mesh {
    const plate = new THREE.Mesh(new THREE.PlaneGeometry(1.9, 0.445),
      new THREE.MeshStandardMaterial({ map: this.texture(nameplate(name)), roughness: 0.4, metalness: 0.15, emissive: 0x000000 }));
    plate.receiveShadow = true;
    this.scene.add(plate);
    return plate;
  }

  protected clearPlates(): void {
    for (const plate of this.plates) {
      if (!plate) continue;
      this.scene.remove(plate);
      plate.geometry.dispose();
      const material = plate.material as THREE.MeshStandardMaterial;
      material.map?.dispose();
      material.dispose();
    }
    this.plates = [];
  }

  /** Yalnızca değişen dokuları yeniden çizer; oyun sürerken de çağrılabilir. */
  apply(next: Settings): void {
    const old = this.settings;
    this.settings = { ...next };
    if (next.felt !== old.felt) this.setMap(this.feltMaterial, this.texture(felt(next.felt)));
    if (next.wood !== old.wood) this.setMap(this.woodMaterial, this.texture(wood(next.wood), true));
  }

  showSheet(sheet: Sheet): void { this.setMap(this.paperMaterial, this.texture(paper(sheet, true))); }

  highlightPlate(seat: number | null): void {
    this.dirty = true;
    this.plates.forEach((plate, i) => (plate?.material as THREE.MeshStandardMaterial | undefined)?.emissive.setHex(i === seat ? 0x7a4c08 : 0));
  }

  private resize(): void {
    const { clientWidth: w, clientHeight: h } = this.host;
    if (!w || !h) return;
    this.renderer.setSize(w, h);
    this.camera.aspect = w / h;
    const half = Math.tan((FOV * Math.PI) / 360);
    this.camera.fov = (Math.atan(half * Math.max(1, this.layout.narrowest / this.camera.aspect)) * 360) / Math.PI;
    this.camera.updateProjectionMatrix();
    this.dirty = true;
  }

  // --- Hareket

  protected place(object: THREE.Object3D, slot: Slot): void {
    this.dirty = true;
    this.flights.delete(object);
    object.position.copy(slot.p);
    object.quaternion.copy(slot.q);
    object.scale.setScalar(slot.s ?? 1);
  }

  protected fly(object: THREE.Object3D, to: Slot, duration: number, delay = 0, lift = 0): void {
    this.flights.set(object, { from: null, to, start: performance.now() + delay * 1000, duration: duration * 1000, lift });
  }

  private frame(now: number): void {
    if (!this.dirty && !this.flights.size && !this.ticks.size) return;
    this.dirty = false;
    for (const [object, f] of this.flights) {
      if (now < f.start) continue;
      f.from ??= { p: object.position.clone(), q: object.quaternion.clone(), s: object.scale.x };
      const t = Math.min(1, (now - f.start) / f.duration), eased = 1 - (1 - t) ** 3;
      object.position.lerpVectors(f.from.p, f.to.p, eased);
      object.position.y += f.lift * 4 * eased * (1 - eased);
      object.quaternion.slerpQuaternions(f.from.q, f.to.q, eased);
      object.scale.setScalar(f.from.s + ((f.to.s ?? 1) - f.from.s) * eased);
      if (t === 1) this.flights.delete(object);
    }
    for (const tick of this.ticks) if (!tick(now)) this.ticks.delete(tick);
    this.renderer.render(this.scene, this.camera);
  }

  shake(size: number): void {
    const began = performance.now(), length = 380, home = this.layout.home;
    this.ticks.add((now) => {
      const t = (now - began) / length;
      this.camera.position.copy(home);
      if (t >= 1) return false;
      const amount = size * (1 - t) ** 1.6, wave = Math.cos(t * 9 * Math.PI);
      this.camera.position.x += amount * 0.5 * wave;
      this.camera.position.y -= amount * wave;
      return true;
    });
  }

  private dotTexture?: THREE.Texture;
  protected dust(at: THREE.Vector3, big: boolean): void {
    this.dotTexture ??= new THREE.CanvasTexture(softDot());
    const group = new THREE.Group();
    const puffs = Array.from({ length: big ? 46 : 28 }, () => {
      const sprite = new THREE.Sprite(new THREE.SpriteMaterial({ map: this.dotTexture!, color: 0xede0c2, transparent: true, depthWrite: false }));
      const angle = range(0, 2 * Math.PI);
      sprite.position.set(at.x + Math.cos(angle) * 0.9, 0.08, at.z + Math.sin(angle) * 0.9);
      group.add(sprite);
      return { sprite, speed: v(Math.cos(angle), range(0.1, 0.45), Math.sin(angle)).multiplyScalar(range(1.2, big ? 3 : 2.2)), size: range(0.35, 0.8), life: range(0.5, 1), from: sprite.position.clone() };
    });
    this.scene.add(group);
    const began = performance.now();
    this.ticks.add((now) => {
      const time = (now - began) / 1000;
      for (const p of puffs) {
        const t = Math.min(1, time / p.life);
        p.sprite.position.copy(p.from).addScaledVector(p.speed, (1 - Math.exp(-3.4 * time)) / 3.4);
        p.sprite.scale.setScalar(p.size * (0.7 + t));
        p.sprite.material.opacity = 0.2 * (1 - t);
      }
      if (time < 1) return true;
      this.scene.remove(group);
      puffs.forEach((p) => p.sprite.material.dispose());
      return false;
    });
  }

  // --- İşaretçi

  protected aim(clientX: number, clientY: number): THREE.Ray {
    const box = this.renderer.domElement.getBoundingClientRect();
    this.raycaster.setFromCamera(new THREE.Vector2(((clientX - box.left) / box.width) * 2 - 1, 1 - ((clientY - box.top) / box.height) * 2), this.camera);
    return this.raycaster.ray;
  }

  /** Dünya noktasının sahne içindeki piksel konumu. */
  protected project(point: THREE.Vector3): { x: number; y: number } {
    const p = point.clone().project(this.camera);
    return { x: ((p.x + 1) / 2) * this.host.clientWidth, y: ((1 - p.y) / 2) * this.host.clientHeight };
  }

  abstract bubblePoint(seat: number): { x: number; y: number };
}

/** Yansımalar için tavan aydınlığı. */
export function roomLight(renderer: THREE.WebGLRenderer): THREE.Texture {
  const env = new THREE.CanvasTexture(environment());
  env.mapping = THREE.EquirectangularReflectionMapping;
  env.colorSpace = THREE.SRGBColorSpace;
  const pmrem = new THREE.PMREMGenerator(renderer);
  const texture = pmrem.fromEquirectangular(env).texture;
  pmrem.dispose();
  env.dispose();
  return texture;
}

function roundedShape(x: number, y: number, r: number): THREE.Shape {
  const s = new THREE.Shape();
  s.moveTo(-x + r, -y).lineTo(x - r, -y).absarc(x - r, -y + r, r, -Math.PI / 2, 0, false);
  s.lineTo(x, y - r).absarc(x - r, y - r, r, 0, Math.PI / 2, false);
  s.lineTo(-x + r, y).absarc(-x + r, y - r, r, Math.PI / 2, Math.PI, false);
  s.lineTo(-x, -y + r).absarc(-x + r, -y + r, r, Math.PI, 1.5 * Math.PI, false);
  return s;
}

function planarUV(geometry: THREE.BufferGeometry, w: number, h: number): void {
  const pos = geometry.getAttribute("position"), uv = geometry.getAttribute("uv");
  for (let i = 0; i < pos.count; i++) uv.setXY(i, pos.getX(i) / w + 0.5, pos.getY(i) / h + 0.5);
}
