import Foundation

public enum PanelPlacement {
    public static func restoredOrigin(
        savedX: Double?,
        savedY: Double?,
        width: Double,
        height: Double,
        screens: [(x: Double, y: Double, width: Double, height: Double)],
        fallbackX: Double,
        fallbackY: Double
    ) -> (x: Double, y: Double) {
        guard let savedX, let savedY, !screens.isEmpty else {
            return (fallbackX, fallbackY)
        }

        let panel = (x: savedX, y: savedY, width: width, height: height)
        let visible = screens.contains { screen in
            intersectionArea(panel, screen) >= min(40 * 40, width * height * 0.25)
        }
        if visible {
            return (savedX, savedY)
        }
        return (fallbackX, fallbackY)
    }

    private static func intersectionArea(
        _ a: (x: Double, y: Double, width: Double, height: Double),
        _ b: (x: Double, y: Double, width: Double, height: Double)
    ) -> Double {
        let left = max(a.x, b.x)
        let bottom = max(a.y, b.y)
        let right = min(a.x + a.width, b.x + b.width)
        let top = min(a.y + a.height, b.y + b.height)
        let width = right - left
        let height = top - bottom
        guard width > 0, height > 0 else { return 0 }
        return width * height
    }
}
