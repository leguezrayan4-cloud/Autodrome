import Foundation
import UIKit

/// Finition de peinture réellement traduite en paramètres PBR SceneKit (`roughness` / `metalness`).
enum PaintFinish: String, CaseIterable, Identifiable {
    case gloss
    case metallic
    case satin
    case matte

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .gloss: return "Brillant"
        case .metallic: return "Métallisé"
        case .satin: return "Satiné"
        case .matte: return "Mat"
        }
    }

    var roughness: CGFloat {
        switch self {
        case .gloss: return 0.14
        case .metallic: return 0.22
        case .satin: return 0.44
        case .matte: return 0.78
        }
    }

    var metalness: CGFloat {
        switch self {
        case .gloss: return 0.25
        case .metallic: return 0.82
        case .satin: return 0.38
        case .matte: return 0.08
        }
    }
}

struct PaintSwatch: Identifiable, Equatable {
    let id: String
    let name: String
    let hex: String
    let price: Int

    static let presets: [PaintSwatch] = [
        PaintSwatch(id: "crimson", name: "Rouge Corsa", hex: "#C81E24", price: 2_500),
        PaintSwatch(id: "obsidian", name: "Noir Obsidienne", hex: "#14161A", price: 1_800),
        PaintSwatch(id: "pearl", name: "Blanc Nacré", hex: "#E8EAEF", price: 2_200),
        PaintSwatch(id: "midnight", name: "Bleu Nuit", hex: "#122B5C", price: 2_800),
        PaintSwatch(id: "graphite", name: "Gris Titane", hex: "#505660", price: 2_000),
        PaintSwatch(id: "emerald", name: "Vert Britannique", hex: "#0E4A36", price: 3_200),
        PaintSwatch(id: "amber", name: "Orange Papaya", hex: "#E06D1F", price: 3_400),
        PaintSwatch(id: "silver", name: "Argent Liquide", hex: "#B9C0CA", price: 2_400)
    ]
}

struct CaliperSwatch: Identifiable, Equatable {
    let id: String
    let name: String
    let hex: String
    let price: Int

    static let presets: [CaliperSwatch] = [
        CaliperSwatch(id: "red", name: "Rouge", hex: "#D92323", price: 900),
        CaliperSwatch(id: "yellow", name: "Jaune", hex: "#EAB308", price: 950),
        CaliperSwatch(id: "cyan", name: "Bleu Céramique", hex: "#2563EB", price: 1_100),
        CaliperSwatch(id: "silver", name: "Aluminium", hex: "#9CA3AF", price: 600),
        CaliperSwatch(id: "gold", name: "Or Anodisé", hex: "#B45309", price: 1_200)
    ]
}

struct WheelFinishPreset: Identifiable, Equatable {
    let id: String
    let name: String
    let hex: String
    let price: Int

    static let presets: [WheelFinishPreset] = [
        WheelFinishPreset(id: "alloy", name: "Alliage Clair", hex: "#C8CDD6", price: 1_500),
        WheelFinishPreset(id: "gunmetal", name: "Anthracite", hex: "#434952", price: 2_200),
        WheelFinishPreset(id: "satin-black", name: "Noir Satiné", hex: "#191B20", price: 2_500),
        WheelFinishPreset(id: "bronze", name: "Bronze Forgé", hex: "#8B6944", price: 3_100)
    ]
}

extension UIColor {
    convenience init?(hexString: String) {
        var cleaned = hexString.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        if cleaned.hasPrefix("#") { cleaned.removeFirst() }
        guard cleaned.count == 6, let value = UInt32(cleaned, radix: 16) else { return nil }
        let r = CGFloat((value & 0xFF0000) >> 16) / 255.0
        let g = CGFloat((value & 0x00FF00) >> 8) / 255.0
        let b = CGFloat(value & 0x0000FF) / 255.0
        self.init(red: r, green: g, blue: b, alpha: 1.0)
    }
}
