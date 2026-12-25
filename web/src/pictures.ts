import * as THREE from "three";
import { ITEMS, ItemId } from "./kantin";
import { disposeModel, makeItem, teaGlass } from "./props";
import { roomLight } from "./stage";

/** Kantin listesindeki resimler: masadaki 3D modellerin stüdyo ışığında çekilmiş hâli. İlk açılışta bir kez üretilir. */
let pictures: Map<ItemId, HTMLCanvasElement> | null = null;

export function pictureOf(id: ItemId): HTMLCanvasElement {
  pictures ??= shoot();
  const source = pictures.get(id)!, copy = document.createElement("canvas");
  copy.width = source.width;
  copy.height = source.height;
  copy.getContext("2d")!.drawImage(source, 0, 0);
  return copy;
}

function shoot(): Map<ItemId, HTMLCanvasElement> {
  const W = 300, H = 200, renderer = new THREE.WebGLRenderer({ antialias: true, alpha: true, preserveDrawingBuffer: true });
  renderer.setSize(W, H, false);
  const environment = roomLight(renderer), result = new Map<ItemId, HTMLCanvasElement>();
  for (const { id } of ITEMS) {
    const scene = new THREE.Scene(), root = new THREE.Group();
    scene.environment = environment;
    scene.environmentIntensity = 0.7;
    if (id === "round") for (const [x, z] of [[-0.52, 0.12], [0, -0.42], [0.52, 0.12]] as const) root.add(teaGlass().translateX(x).translateZ(z));
    else root.add(makeItem(id));
    scene.add(root);
    for (const [power, x, y, z] of [[2.6, -3, 6, 4], [1.2, 5, 3, 5]] as const) {
      const light = new THREE.DirectionalLight(0xffffff, power);
      light.position.set(x, y, z);
      scene.add(light);
    }
    const { center, radius } = new THREE.Box3().setFromObject(root).getBoundingSphere(new THREE.Sphere());
    const camera = new THREE.PerspectiveCamera(26, W / H, 0.1, 50), isFlat = ["nazar", "tespih", "simit", "toast"].includes(id);
    camera.position.copy(center).addScaledVector(new THREE.Vector3(0, isFlat ? 1.5 : 0.55, 1).normalize(), radius * 4.3);
    camera.lookAt(center);
    renderer.render(scene, camera);
    const canvas = document.createElement("canvas");
    canvas.width = W;
    canvas.height = H;
    canvas.getContext("2d")!.drawImage(renderer.domElement, 0, 0);
    result.set(id, canvas);
    disposeModel(root);
  }
  environment.dispose();
  renderer.dispose();
  renderer.forceContextLoss();
  return result;
}
