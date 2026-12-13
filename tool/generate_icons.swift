import AppKit
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

// Exact 5 SVG paths from assets/branding/logo.svg (viewBox 0 0 1920 1920)
let svgPaths: [String] = [
    "M926.179,603.662H291.503c-95.725.241-171.116,87.018-171.168,179.99l-.192,344.13c-.057,102.927,78.293,188.248,181.03,188.299l134.789.068c24.059,3.293,44.415,23.054,44.476,48.302l.434,179.853,235.515-215.277c11.227-10.262,25.931-12.932,41.216-12.936l482.101-.127c29.878-.008,57.28-9.835,82.313-24.567,60.43-35.564,92.95-101.333,91.367-170.917l-2.138-93.945c-4.828-67.029-19.801-131.97-48.57-192.539-11.577-24.374-25.463-46.796-46.183-63.66-69.455-56.53-176.272-76.86-265.001-91.137-16.367-2.634-27.59-16.002-27.595-31.074-.005-16.081,11.83-29.553,28.897-32.368,78.837-13.002,157.602-26.318,228.061-65.452,41.889-23.266,72.582-56.59,92.085-100.269,17.835-39.943,32.602-79.944,41.109-123.108l17.201-87.27c3.303-16.758,16.14-27.646,32.406-27.118,15.44.501,27.385,12.597,29.672,29.801,9.389,70.633,25.738,138.551,55.171,203.355,21.534,47.411,53.913,83.499,100.397,107.122,71.848,36.513,142.364,50.138,221.398,62.448,16.57,2.581,28.173,15.129,28.763,30.491.569,14.834-9.615,30.083-26.227,32.856-85.926,14.343-189.741,35.034-258.584,87.715-69.534,53.21-102.545,194.558-102.761,281.508l-.242,97.546c-.237,95.562-54.404,180.084-135.055,230.264-41.06,23.032-84.799,38.571-133.457,38.583l-475.347.116-294.634,273.073c-17.026,15.78-34.327,25.084-57.114,17.204-19.429-6.719-34.286-25.005-34.304-48.908l-.176-240.886-102.73-1.161c-138.947-10.505-250.969-125.404-255.99-266.521l-1.518-348.205c-.506-116.033,63.263-222.687,168.64-271.028,34.421-15.79,70.576-24.859,109.562-24.869h951.996l-324.941,100.616Z",
    "M1461.668,899.535c10.392-37.923,21.964-71.161,39.367-104.365,43.278-85.624,110.602-120.143,198.564-147.297-31.054-9.593-58.47-20.604-86.445-34.664-84.109-43.997-126.068-112.106-151.306-204.362-10.071,32.184-20.92,62.027-36.288,91.462-44.885,84.15-111.652,119.51-198.704,147.867,34.589,11.822,65.177,22.763,94.845,39.559,81.54,45.175,117.069,125.318,139.968,211.8Z",
    "M1760.953,476.356c-.889,3.602-5.595,8.767-8.475,8.828-3.756.08-8.427-4.883-9.389-8.93l-11.532-48.54c-10.799-45.456-57.782-56.994-99.976-64.974-4.089-.773-9.246-4.986-9.571-8.692-.292-3.337,4.564-9.169,7.853-9.988l50.323-12.53c23.908-5.953,42.742-24.868,49.055-48.322l14.363-53.364c.822-3.054,5.924-7.967,8.887-7.528s7.667,5.511,8.408,8.42l12.72,49.91c6.407,25.141,25.572,44.884,51.256,51.253l49.799,12.35c2.592.643,7.475,5.511,8.08,8.107.707,3.03-4.16,8.561-7.248,9.334l-48.371,12.118c-26.043,6.525-47.508,26.875-53.948,52.971l-12.234,49.575Z",
    "M725.623,991.212h-149.32v94.136h176.371v73.037h-271.319v-393.86h271.861v73.308h-176.912v83.046h149.32v70.332Z",
    "M886.304,1085.349h165.28v73.037h-260.228v-393.86h94.948v320.823Z",
]

enum SvgToken {
    case cmd(Character)
    case num(CGFloat)
}

func tokenizeSvgPath(_ d: String) -> [SvgToken] {
    let pattern = #"([MmLlHhVvCcSsZz])|([-+]?(?:\d+\.\d*|\.\d+|\d+)(?:[eE][-+]?\d+)?)"#
    let regex = try! NSRegularExpression(pattern: pattern)
    let ns = d as NSString
    let matches = regex.matches(in: d, range: NSRange(location: 0, length: ns.length))
    var tokens: [SvgToken] = []
    for m in matches {
        if m.range(at: 1).location != NSNotFound {
            let s = ns.substring(with: m.range(at: 1))
            if let ch = s.first { tokens.append(.cmd(ch)) }
        } else if m.range(at: 2).location != NSNotFound {
            let s = ns.substring(with: m.range(at: 2))
            if let val = Double(s) { tokens.append(.num(CGFloat(val))) }
        }
    }
    return tokens
}

func parseSvgToCGPath(_ d: String) -> CGPath {
    let tokens = tokenizeSvgPath(d)
    let path = CGMutablePath()
    var i = 0
    var cur = CGPoint.zero
    var start = CGPoint.zero
    var lastCtrl: CGPoint? = nil
    var activeCmd: Character = "M"

    func nextNum() -> CGFloat {
        guard i < tokens.count, case let .num(v) = tokens[i] else {
            fatalError("Expected SVG number at token \(i)")
        }
        i += 1
        return v
    }

    func hasNextNum() -> Bool {
        if i >= tokens.count { return false }
        if case .num = tokens[i] { return true }
        return false
    }

    while i < tokens.count {
        if case let .cmd(c) = tokens[i] {
            activeCmd = c
            i += 1
        }
        switch activeCmd {
        case "M":
            let p = CGPoint(x: nextNum(), y: nextNum())
            path.move(to: p); cur = p; start = p; lastCtrl = nil; activeCmd = "L"
        case "m":
            let p = CGPoint(x: cur.x + nextNum(), y: cur.y + nextNum())
            path.move(to: p); cur = p; start = p; lastCtrl = nil; activeCmd = "l"
        case "L":
            while hasNextNum() {
                let p = CGPoint(x: nextNum(), y: nextNum()); path.addLine(to: p); cur = p
            }
            lastCtrl = nil
        case "l":
            while hasNextNum() {
                let p = CGPoint(x: cur.x + nextNum(), y: cur.y + nextNum()); path.addLine(to: p); cur = p
            }
            lastCtrl = nil
        case "H":
            while hasNextNum() {
                let p = CGPoint(x: nextNum(), y: cur.y); path.addLine(to: p); cur = p
            }
            lastCtrl = nil
        case "h":
            while hasNextNum() {
                let p = CGPoint(x: cur.x + nextNum(), y: cur.y); path.addLine(to: p); cur = p
            }
            lastCtrl = nil
        case "V":
            while hasNextNum() {
                let p = CGPoint(x: cur.x, y: nextNum()); path.addLine(to: p); cur = p
            }
            lastCtrl = nil
        case "v":
            while hasNextNum() {
                let p = CGPoint(x: cur.x, y: cur.y + nextNum()); path.addLine(to: p); cur = p
            }
            lastCtrl = nil
        case "C":
            while hasNextNum() {
                let c1 = CGPoint(x: nextNum(), y: nextNum())
                let c2 = CGPoint(x: nextNum(), y: nextNum())
                let end = CGPoint(x: nextNum(), y: nextNum())
                path.addCurve(to: end, control1: c1, control2: c2)
                lastCtrl = c2; cur = end
            }
        case "c":
            while hasNextNum() {
                let c1 = CGPoint(x: cur.x + nextNum(), y: cur.y + nextNum())
                let c2 = CGPoint(x: cur.x + nextNum(), y: cur.y + nextNum())
                let end = CGPoint(x: cur.x + nextNum(), y: cur.y + nextNum())
                path.addCurve(to: end, control1: c1, control2: c2)
                lastCtrl = c2; cur = end
            }
        case "S":
            while hasNextNum() {
                let c1 = lastCtrl.map { CGPoint(x: 2 * cur.x - $0.x, y: 2 * cur.y - $0.y) } ?? cur
                let c2 = CGPoint(x: nextNum(), y: nextNum())
                let end = CGPoint(x: nextNum(), y: nextNum())
                path.addCurve(to: end, control1: c1, control2: c2)
                lastCtrl = c2; cur = end
            }
        case "s":
            while hasNextNum() {
                let c1 = lastCtrl.map { CGPoint(x: 2 * cur.x - $0.x, y: 2 * cur.y - $0.y) } ?? cur
                let c2 = CGPoint(x: cur.x + nextNum(), y: cur.y + nextNum())
                let end = CGPoint(x: cur.x + nextNum(), y: cur.y + nextNum())
                path.addCurve(to: end, control1: c1, control2: c2)
                lastCtrl = c2; cur = end
            }
        case "Z", "z":
            path.closeSubpath(); cur = start; lastCtrl = nil
        default:
            fatalError("Unsupported SVG command: \(activeCmd)")
        }
    }
    return path
}

let parsedPaths: [CGPath] = svgPaths.map { parseSvgToCGPath($0) }
let combinedPath = CGMutablePath()
for p in parsedPaths { combinedPath.addPath(p) }
let logoBounds = combinedPath.boundingBoxOfPath

enum IconBackgroundStyle {
    case transparent
    case flatSolid(NSColor)
    case flatRoundedSquare(NSColor, cornerFraction: CGFloat)
    case flatCircle(NSColor)
}

func renderIconPng(
    pixelSize: Int,
    logoWidthFraction: CGFloat,
    markColor: NSColor,
    background: IconBackgroundStyle,
    opaqueRgb: Bool = false,
    outputPath: String
) throws {
    let w = CGFloat(pixelSize)
    let h = CGFloat(pixelSize)
    let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
    let bitmapInfo = opaqueRgb
        ? CGImageAlphaInfo.noneSkipLast.rawValue
        : CGImageAlphaInfo.premultipliedLast.rawValue

    guard let cg = CGContext(
        data: nil,
        width: pixelSize,
        height: pixelSize,
        bitsPerComponent: 8,
        bytesPerRow: pixelSize * 4,
        space: colorSpace,
        bitmapInfo: bitmapInfo
    ) else {
        fatalError("Could not create CGContext \(pixelSize)x\(pixelSize)")
    }

    cg.setAllowsAntialiasing(true)
    cg.setShouldAntialias(true)
    cg.interpolationQuality = .high

    cg.translateBy(x: 0, y: h)
    cg.scaleBy(x: 1, y: -1)

    switch background {
    case .transparent:
        cg.clear(CGRect(x: 0, y: 0, width: w, height: h))
    case let .flatSolid(bgColor):
        cg.setFillColor(bgColor.cgColor)
        cg.fill(CGRect(x: 0, y: 0, width: w, height: h))
    case let .flatRoundedSquare(bgColor, cornerFrac):
        cg.clear(CGRect(x: 0, y: 0, width: w, height: h))
        let inset = w * 0.03
        let rect = CGRect(x: inset, y: inset, width: w - 2 * inset, height: h - 2 * inset)
        let r = rect.width * cornerFrac
        cg.addPath(CGPath(roundedRect: rect, cornerWidth: r, cornerHeight: r, transform: nil))
        cg.setFillColor(bgColor.cgColor)
        cg.fillPath()
    case let .flatCircle(bgColor):
        cg.clear(CGRect(x: 0, y: 0, width: w, height: h))
        let inset = w * 0.03
        cg.setFillColor(bgColor.cgColor)
        cg.fillEllipse(in: CGRect(x: inset, y: inset, width: w - 2 * inset, height: h - 2 * inset))
    }

    if logoWidthFraction > 0 {
        let targetLogoW = w * logoWidthFraction
        let scale = targetLogoW / logoBounds.width
        let opticalOffsetX = -w * 0.010
        let opticalOffsetY = w * 0.005
        let tx = (w / 2.0) - (logoBounds.midX * scale) + opticalOffsetX
        let ty = (h / 2.0) - (logoBounds.midY * scale) + opticalOffsetY

        cg.saveGState()
        cg.translateBy(x: tx, y: ty)
        cg.scaleBy(x: scale, y: scale)
        cg.setFillColor(markColor.cgColor)
        for p in parsedPaths {
            cg.addPath(p)
            cg.fillPath()
        }
        cg.restoreGState()
    }

    guard let cgImage = cg.makeImage() else {
        fatalError("Failed to make CGImage for \(outputPath)")
    }
    let url = URL(fileURLWithPath: outputPath)
    try FileManager.default.createDirectory(
        at: url.deletingLastPathComponent(),
        withIntermediateDirectories: true
    )
    guard let dest = CGImageDestinationCreateWithURL(
        url as CFURL,
        UTType.png.identifier as CFString,
        1,
        nil
    ) else {
        fatalError("Failed to create PNG destination for \(outputPath)")
    }
    CGImageDestinationAddImage(dest, cgImage, nil)
    if !CGImageDestinationFinalize(dest) {
        fatalError("Failed to finalize PNG at \(outputPath)")
    }
}

let scriptUrl = URL(fileURLWithPath: CommandLine.arguments[0]).standardizedFileURL
let projectRoot = scriptUrl.deletingLastPathComponent().deletingLastPathComponent().path

let brandDark = NSColor(srgbRed: 9.0 / 255.0, green: 9.0 / 255.0, blue: 11.0 / 255.0, alpha: 1.0)
let flatWhite = NSColor(srgbRed: 1.0, green: 1.0, blue: 1.0, alpha: 1.0)

// 1. Android Adaptive (108dp canvas, 45.5% logo width safely inside 66dp circle) & Legacy Icons
let androidDensities: [(folder: String, adaptivePx: Int, legacyPx: Int)] = [
    ("mipmap-mdpi", 108, 48),
    ("mipmap-hdpi", 162, 72),
    ("mipmap-xhdpi", 216, 96),
    ("mipmap-xxhdpi", 324, 144),
    ("mipmap-xxxhdpi", 432, 192),
]

for d in androidDensities {
    let dir = "\(projectRoot)/android/app/src/main/res/\(d.folder)"
    try renderIconPng(pixelSize: d.adaptivePx, logoWidthFraction: 0.455, markColor: brandDark, background: .transparent, outputPath: "\(dir)/ic_launcher_foreground.png")
    try renderIconPng(pixelSize: d.adaptivePx, logoWidthFraction: 0.455, markColor: .black, background: .transparent, outputPath: "\(dir)/ic_launcher_monochrome.png")
    try renderIconPng(pixelSize: d.adaptivePx, logoWidthFraction: 0.0, markColor: flatWhite, background: .flatSolid(flatWhite), opaqueRgb: true, outputPath: "\(dir)/ic_launcher_background.png")
    try renderIconPng(pixelSize: d.legacyPx, logoWidthFraction: 0.62, markColor: brandDark, background: .flatRoundedSquare(flatWhite, cornerFraction: 0.22), outputPath: "\(dir)/ic_launcher.png")
    try renderIconPng(pixelSize: d.legacyPx, logoWidthFraction: 0.58, markColor: brandDark, background: .flatCircle(flatWhite), outputPath: "\(dir)/ic_launcher_round.png")
}

// 2. Flutter assets/icons/*
try renderIconPng(pixelSize: 1024, logoWidthFraction: 0.455, markColor: brandDark, background: .transparent, outputPath: "\(projectRoot)/assets/icons/android-icon-foreground.png")
try renderIconPng(pixelSize: 1024, logoWidthFraction: 0.455, markColor: .black, background: .transparent, outputPath: "\(projectRoot)/assets/icons/android-icon-monochrome.png")
try renderIconPng(pixelSize: 1024, logoWidthFraction: 0.0, markColor: flatWhite, background: .flatSolid(flatWhite), opaqueRgb: true, outputPath: "\(projectRoot)/assets/icons/android-icon-background.png")
try renderIconPng(pixelSize: 1024, logoWidthFraction: 0.62, markColor: brandDark, background: .flatSolid(flatWhite), opaqueRgb: true, outputPath: "\(projectRoot)/assets/icons/app-icon.png")
try renderIconPng(pixelSize: 512, logoWidthFraction: 0.62, markColor: brandDark, background: .flatSolid(flatWhite), opaqueRgb: true, outputPath: "\(projectRoot)/assets/icons/icon-512.png")
try renderIconPng(pixelSize: 1024, logoWidthFraction: 0.56, markColor: brandDark, background: .transparent, outputPath: "\(projectRoot)/assets/icons/splash-icon.png")

// 3. iOS AppIcon.appiconset (strict 24-bit opaque RGB without alpha channel for App Store Connect compliance)
let iosIcons: [(name: String, px: Int)] = [
    ("Icon-App-1024x1024@1x.png", 1024),
    ("Icon-App-20x20@1x.png", 20),
    ("Icon-App-20x20@2x.png", 40),
    ("Icon-App-20x20@3x.png", 60),
    ("Icon-App-29x29@1x.png", 29),
    ("Icon-App-29x29@2x.png", 58),
    ("Icon-App-29x29@3x.png", 87),
    ("Icon-App-40x40@1x.png", 40),
    ("Icon-App-40x40@2x.png", 80),
    ("Icon-App-40x40@3x.png", 120),
    ("Icon-App-60x60@2x.png", 120),
    ("Icon-App-60x60@3x.png", 180),
    ("Icon-App-76x76@1x.png", 76),
    ("Icon-App-76x76@2x.png", 152),
    ("Icon-App-83.5x83.5@2x.png", 167),
]

for item in iosIcons {
    try renderIconPng(
        pixelSize: item.px,
        logoWidthFraction: 0.62,
        markColor: brandDark,
        background: .flatSolid(flatWhite),
        opaqueRgb: true,
        outputPath: "\(projectRoot)/ios/Runner/Assets.xcassets/AppIcon.appiconset/\(item.name)"
    )
}

// 4. iOS LaunchImage.imageset
for (name, px) in [("LaunchImage.png", 128), ("LaunchImage@2x.png", 256), ("LaunchImage@3x.png", 384)] {
    try renderIconPng(
        pixelSize: px,
        logoWidthFraction: 0.56,
        markColor: brandDark,
        background: .transparent,
        outputPath: "\(projectRoot)/ios/Runner/Assets.xcassets/LaunchImage.imageset/\(name)"
    )
}

print("Generated all flat uncropped Android & iOS launcher icons successfully!")
