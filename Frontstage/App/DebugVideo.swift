#if DEBUG
  import AVFoundation
  import CoreGraphics
  import CoreText
  import Foundation

  /// Erzeugt ein kleines Video für Tests und Bildschirmfotos: farbige Fläche, wandernder Balken und die Sekunde als
  /// Zahl. So liegt keine Videodatei im Repo, und jedes Bild verrät seine Zeit.
  enum DebugVideo {
    enum Failure: Error { case notWritten }

    static let framesPerSecond: Int32 = 10

    /// Swift-Hinweis: `nonisolated`, damit das Kodieren nicht den Hauptthread belegt.
    nonisolated static func write(
      to url: URL, seconds: Int, size: CGSize = CGSize(width: 640, height: 360), transform: CGAffineTransform = .identity
    ) async throws {
      try? FileManager.default.removeItem(at: url)
      let writer = try AVAssetWriter(outputURL: url, fileType: .mp4)
      let input = AVAssetWriterInput(
        mediaType: .video,
        outputSettings: [
          AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: Int(size.width), AVVideoHeightKey: Int(size.height),
        ])
      input.expectsMediaDataInRealTime = false
      input.transform = transform
      let adaptor = AVAssetWriterInputPixelBufferAdaptor(
        assetWriterInput: input,
        sourcePixelBufferAttributes: [
          kCVPixelBufferPixelFormatTypeKey as String: Int(kCVPixelFormatType_32BGRA),
          kCVPixelBufferWidthKey as String: Int(size.width), kCVPixelBufferHeightKey as String: Int(size.height),
        ])
      writer.add(input)
      guard writer.startWriting() else { throw writer.error ?? Failure.notWritten }
      writer.startSession(atSourceTime: .zero)
      let count = seconds * Int(framesPerSecond)
      for frame in 0..<count {
        while !input.isReadyForMoreMediaData {
          guard writer.status == .writing else { throw writer.error ?? Failure.notWritten }
          try await Task.sleep(for: .milliseconds(5))
        }
        guard let pool = adaptor.pixelBufferPool, let buffer = makeBuffer(from: pool) else { throw Failure.notWritten }
        draw(second: frame / Int(framesPerSecond), progress: Double(frame) / Double(count), into: buffer, size: size)
        guard adaptor.append(buffer, withPresentationTime: CMTime(value: Int64(frame), timescale: framesPerSecond)) else {
          throw writer.error ?? Failure.notWritten
        }
      }
      input.markAsFinished()
      writer.endSession(atSourceTime: CMTime(value: Int64(count), timescale: framesPerSecond))
      await writer.finishWriting()
      guard writer.status == .completed else { throw writer.error ?? Failure.notWritten }
    }

    nonisolated private static func makeBuffer(from pool: CVPixelBufferPool) -> CVPixelBuffer? {
      var buffer: CVPixelBuffer?
      CVPixelBufferPoolCreatePixelBuffer(nil, pool, &buffer)
      return buffer
    }

    nonisolated private static func draw(second: Int, progress: Double, into buffer: CVPixelBuffer, size: CGSize) {
      CVPixelBufferLockBaseAddress(buffer, [])
      defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
      guard
        let context = CGContext(
          data: CVPixelBufferGetBaseAddress(buffer), width: Int(size.width), height: Int(size.height),
          bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(buffer), space: CGColorSpaceCreateDeviceRGB(),
          bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
      else { return }
      context.setFillColor(CGColor(red: 0.13, green: 0.32, blue: 0.42, alpha: 1))
      context.fill(CGRect(origin: .zero, size: size))
      context.setFillColor(CGColor(red: 0.98, green: 0.76, blue: 0.3, alpha: 1))
      context.fill(CGRect(x: 0, y: 0, width: size.width * progress, height: size.height * 0.08))
      let attributes: [NSAttributedString.Key: Any] = [
        NSAttributedString.Key(kCTFontAttributeName as String): CTFontCreateWithName(
          "Helvetica-Bold" as CFString, size.height * 0.4, nil),
        NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(red: 1, green: 1, blue: 1, alpha: 1),
      ]
      let line = CTLineCreateWithAttributedString(NSAttributedString(string: "\(second)", attributes: attributes))
      let width = CTLineGetTypographicBounds(line, nil, nil, nil)
      context.textPosition = CGPoint(x: (size.width - width) / 2, y: size.height * 0.38)
      CTLineDraw(line, context)
    }
  }
#endif
