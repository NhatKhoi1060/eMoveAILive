import SwiftUI
import UIKit

enum NKRLTheme {
    static let orange = Color(red: 1.0, green: 0.416, blue: 0.0)       // #FF6A00
    static let orangeSoft = Color(red: 1.0, green: 0.416, blue: 0.0).opacity(0.12)
    static let navy = Color(red: 0.043, green: 0.075, blue: 0.169)     // #0B132B
    static let cyan = Color(red: 0.0, green: 0.831, blue: 1.0)         // #00D4FF
    static let background = Color(UIColor.systemGroupedBackground)
    static let cardBackground = Color(UIColor.secondarySystemGroupedBackground)
}

/// Imou Sense style corner-bracket reticle around AI detections.
struct ReticleCornersShape: Shape {
    var cornerLength: CGFloat = 14

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let len = min(cornerLength, min(rect.width, rect.height) * 0.35)

        // Top-left
        path.move(to: CGPoint(x: rect.minX, y: rect.minY + len))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.minX + len, y: rect.minY))

        // Top-right
        path.move(to: CGPoint(x: rect.maxX - len, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + len))

        // Bottom-right
        path.move(to: CGPoint(x: rect.maxX, y: rect.maxY - len))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.maxX - len, y: rect.maxY))

        // Bottom-left
        path.move(to: CGPoint(x: rect.minX + len, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY - len))

        return path
    }
}
