import Flutter
import UIKit
import CoreImage

@main
@objc class AppDelegate: FlutterAppDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    GeneratedPluginRegistrant.register(with: self)

    let controller = window?.rootViewController as! FlutterViewController
    let channel = FlutterMethodChannel(
      name: "com.cheesemoment.weddingsnap/color_space",
      binaryMessenger: controller.binaryMessenger
    )

    channel.setMethodCallHandler { (call, result) in
      if call.method == "convertToSrgb" {
        guard let bytes = call.arguments as? FlutterStandardTypedData else {
          result(FlutterError(code: "INVALID_ARG", message: "Expected Uint8List", details: nil))
          return
        }
        self.convertToSrgb(imageData: bytes.data) { converted in
          if let converted = converted {
            result(FlutterStandardTypedData(bytes: converted))
          } else {
            // Conversion not needed or failed — return original
            result(bytes)
          }
        }
      } else {
        result(FlutterMethodNotImplemented)
      }
    }

    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  /// Converts image to sRGB color space and applies EXIF orientation.
  ///
  /// Uses CIImage which natively handles EXIF orientation when
  /// `.applyOrientationProperty` is set to true. This ensures portrait
  /// photos (HEIC/JPEG with EXIF orientation ≠ 1) are correctly rotated.
  private func convertToSrgb(imageData: Data, completion: @escaping (Data?) -> Void) {
    DispatchQueue.global(qos: .userInitiated).async {
      // 1. Read EXIF orientation from the source to decide if processing is needed
      guard let source = CGImageSourceCreateWithData(imageData as CFData, nil) else {
        completion(nil)
        return
      }

      let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [String: Any]
      let orientation = properties?[kCGImagePropertyOrientation as String] as? UInt32 ?? 1

      // Check color space from CGImage
      if let cgImage = CGImageSourceCreateImageAtIndex(source, 0, nil) {
        let colorSpace = cgImage.colorSpace
        let spaceName = colorSpace?.name as String?
        let isAlreadySrgb = spaceName == CGColorSpace.sRGB as String

        // If already sRGB and orientation is normal, no processing needed
        if isAlreadySrgb && orientation == 1 {
          completion(nil)
          return
        }
      }

      // 2. Use CIImage with applyOrientationProperty to handle EXIF rotation
      guard let ciImage = CIImage(
        data: imageData,
        options: [.applyOrientationProperty: true]
      ) else {
        completion(nil)
        return
      }

      // 3. Render to sRGB with orientation applied
      let srgb = CGColorSpace(name: CGColorSpace.sRGB)!
      let context = CIContext(options: [.workingColorSpace: srgb])

      guard let cgImage = context.createCGImage(
        ciImage, from: ciImage.extent,
        format: .RGBA8, colorSpace: srgb
      ) else {
        completion(nil)
        return
      }

      // 4. Encode as JPEG (quality 0.97 to preserve detail)
      let mutableData = NSMutableData()
      guard let dest = CGImageDestinationCreateWithData(
        mutableData, "public.jpeg" as CFString, 1, nil
      ) else {
        completion(nil)
        return
      }

      let options: [CFString: Any] = [
        kCGImageDestinationLossyCompressionQuality: 0.97
      ]
      CGImageDestinationAddImage(dest, cgImage, options as CFDictionary)
      CGImageDestinationFinalize(dest)

      completion(mutableData as Data)
    }
  }
}
