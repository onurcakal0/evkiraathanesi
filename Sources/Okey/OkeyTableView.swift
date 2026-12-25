import SceneKit
import SwiftUI

struct OkeyTableRepresentable: NSViewRepresentable {
    let game: OkeyModel

    func makeNSView(context: Context) -> OkeyTableView {
        let view = OkeyTableView(frame: .zero)
        view.game = game
        view.scene = game.table.scene
        view.pointOfView = game.table.cameraNode
        view.antialiasingMode = .multisampling4X
        view.preferredFramesPerSecond = 60
        view.isPlaying = true
        return view
    }

    func updateNSView(_ view: OkeyTableView, context: Context) {}
}

/// Tıklamayı ve taş sürüklemeyi 3D ışına çevirip modele iletir.
final class OkeyTableView: SCNView {
    weak var game: OkeyModel?
    private var pressedTile: Tile?
    private var pressPoint = CGPoint.zero
    private var isDragging = false

    override func layout() {
        super.layout()
        if bounds.height > 0 { game?.table.fit(aspect: bounds.width / bounds.height) }
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        pressPoint = convert(event.locationInWindow, from: nil)
        isDragging = false
        pressedTile = game?.tile(at: ray(through: pressPoint))
    }

    override func mouseDragged(with event: NSEvent) {
        guard let pressedTile else { return }
        let point = convert(event.locationInWindow, from: nil)
        if !isDragging, hypot(point.x - pressPoint.x, point.y - pressPoint.y) < 5 { return }
        isDragging = true
        game?.drag(pressedTile, along: ray(through: point))
    }

    override func mouseUp(with event: NSEvent) {
        let ray = ray(through: convert(event.locationInWindow, from: nil))
        if isDragging, let pressedTile { game?.drop(pressedTile, at: ray) } else { game?.click(ray) }
        pressedTile = nil
        isDragging = false
    }

    private func ray(through point: CGPoint) -> Ray {
        let near = simd_float3(unprojectPoint(SCNVector3(point.x, point.y, 0)))
        let far = simd_float3(unprojectPoint(SCNVector3(point.x, point.y, 1)))
        return Ray(origin: near, direction: simd_normalize(far - near))
    }
}
