//
//  QRCodeGenerator.swift
//  ogrenme
//
//  CoreImage ile QR kod üretimi — Etkinlik katılım QR'ları için
//

import CoreImage.CIFilterBuiltins
import UIKit

enum QRCodeGenerator {
    private static let context = CIContext()
    private static let filter = CIFilter.qrCodeGenerator()

    /// Verilen string'den QR kod görseli üretir. Scale ile büyütülür (varsayılan 8).
    static func generate(from string: String, scale: CGFloat = 8) -> UIImage? {
        let data = Data(string.utf8)
        filter.message = data
        filter.correctionLevel = "M"
        guard let outputImage = filter.outputImage else { return nil }
        let scaled = outputImage.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        guard let cgImage = context.createCGImage(scaled, from: scaled.extent) else { return nil }
        return UIImage(cgImage: cgImage)
    }
}
