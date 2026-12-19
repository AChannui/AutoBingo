import ImageIO
import Photos
import UIKit
import UniformTypeIdentifiers

/// Saves photos taken with the in-app camera to the Photos library, so they show up in the
/// Photos app just like a photo taken with the Camera app (whole, uncropped, with the camera's
/// own date/EXIF data). Photos picked from the library are not saved again; they're already there.
///
/// Uses "add only" access (`NSPhotoLibraryAddUsageDescription`): the app can add photos but
/// never read the library. iOS asks once, the first time a photo is saved. If the person says
/// no, saving quietly does nothing and the app carries on as before.
enum PhotoLibrarySaver {
    /// Saves in the background; never blocks or fails the capture flow.
    static func save(_ image: UIImage, metadata: [String: Any]?) {
        Task.detached(priority: .utility) {
            guard await authorized() else { return }
            guard let data = jpegData(image, metadata: metadata) else { return }
            do {
                try await PHPhotoLibrary.shared().performChanges {
                    let request = PHAssetCreationRequest.forAsset()
                    let options = PHAssetResourceCreationOptions()
                    options.uniformTypeIdentifier = UTType.jpeg.identifier
                    request.addResource(with: .photo, data: data, options: options)
                    request.creationDate = Date()
                }
            } catch {
                #if DEBUG
                print("PhotoLibrarySaver: couldn't save photo: \(error)")
                #endif
            }
        }
    }

    private static func authorized() async -> Bool {
        switch PHPhotoLibrary.authorizationStatus(for: .addOnly) {
        case .authorized, .limited:
            return true
        case .notDetermined:
            let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
            return status == .authorized || status == .limited
        default:
            return false
        }
    }

    /// JPEG with the camera's metadata kept. The picker hands over the sensor image plus an
    /// EXIF orientation tag (the same way the Camera app stores it), so we write the raw
    /// `cgImage` with that metadata rather than re-drawing it; that keeps it upright in Photos.
    private static func jpegData(_ image: UIImage, metadata: [String: Any]?) -> Data? {
        guard let cgImage = image.cgImage else { return image.jpegData(compressionQuality: 0.9) }
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(
            data, UTType.jpeg.identifier as CFString, 1, nil
        ) else { return nil }

        var properties = metadata ?? [:]
        properties[kCGImagePropertyOrientation as String] = Int(image.visionOrientation.rawValue)
        properties[kCGImageDestinationLossyCompressionQuality as String] = 0.9
        CGImageDestinationAddImage(destination, cgImage, properties as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { return nil }
        return data as Data
    }
}
