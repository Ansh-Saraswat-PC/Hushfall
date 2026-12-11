import Foundation

/// Something snow can settle on: the top edge of a window, or the ground.
/// Snow is stored as a heightmap of narrow columns along the top edge,
/// relative to the surface, so it travels with the window when you drag it.
public final class Surface {
    public let id: Int
    public let isFloor: Bool
    public internal(set) var rect: Rect
    public internal(set) var cells: [Float]
    /// Columns hidden under a window that is in front of this one.
    public internal(set) var occluded: [Bool]
    public internal(set) var warm = false

    let cellW: Float
    var velocity = Vec2.zero
    var edgeLossL: Float = 0
    var edgeLossR: Float = 0
    var meltWater: Float = 0
    /// Ground only: how much of the Dock below the ground line is buried (0...1).
    var cover: [Float] = []
    var clearing = false

    init(id: Int, rect: Rect, isFloor: Bool, cellW: Float, cells: [Float]? = nil) {
        self.id = id
        self.rect = rect
        self.isFloor = isFloor
        self.cellW = cellW
        let n = Surface.columnCount(width: rect.w, cellW: cellW)
        if let cells, cells.count == n {
            self.cells = cells
        } else {
            self.cells = Array(repeating: 0, count: n)
        }
        self.occluded = Array(repeating: false, count: n)
        self.cover = Array(repeating: 0, count: n)
    }

    static func columnCount(width: Float, cellW: Float) -> Int {
        max(1, Int((width / cellW).rounded(.up)))
    }

    public var volume: Float { cells.reduce(0, +) * cellW }

    func column(at x: Float) -> Int? {
        guard x >= rect.minX else { return nil }
        let i = Int((x - rect.minX) / cellW)
        return i < cells.count ? i : nil
    }

    func columnX(_ i: Int) -> Float {
        rect.minX + (Float(i) + 0.5) * cellW
    }

    /// Window got wider or narrower: stretch the drift to fit.
    func resample(width: Float) {
        let n = Surface.columnCount(width: width, cellW: cellW)
        guard n != cells.count else { return }
        let old = cells
        let m = old.count
        cells = (0..<n).map { j in
            let src = (Float(j) + 0.5) / Float(n) * Float(m)
            return old[min(m - 1, Int(src))]
        }
        occluded = Array(repeating: false, count: n)
        cover = Array(repeating: 0, count: n)
    }
}
