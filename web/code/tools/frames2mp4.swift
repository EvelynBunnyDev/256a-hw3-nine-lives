// frames2mp4.swift — rebuild a screen recording from nine lives' film mode.
// reads frames.txt ("offset <sec>" then "<png path> <sec>" per frame), the take's wav,
// and writes an H.264 + AAC mp4 at a constant frame rate (each output frame shows the
// latest captured frame at that moment, so picture and sound stay in sync).
// usage: swiftc -O tools/frames2mp4.swift -o frames2mp4
//        ./frames2mp4 film/frames.txt take.wav out.mp4 [fps] [outWidth] [Mbps]
// frames are scaled (high-quality interpolation) to outWidth (default 1920) for youtube.
// uses only macOS AVFoundation — no ffmpeg needed.
import AVFoundation
import AppKit

let a = CommandLine.arguments
guard a.count >= 4 else { print("usage: frames2mp4 frames.txt audio.wav out.mp4 [fps]"); exit(1) }
let fps = a.count > 4 ? Int32(a[4])! : 30
var offset = 0.0
var frames: [(String, Double)] = []
for line in try! String(contentsOfFile: a[1]).split(separator: "\n") {
    let p = line.split(separator: " ")
    if p.count < 2 { continue }
    if p[0] == "offset" { offset = Double(p[1])!; continue }
    frames.append((String(p[0]), Double(p[1])! + offset))
}
guard let first = NSImage(contentsOfFile: frames[0].0)?.cgImage(forProposedRect: nil, context: nil, hints: nil) else { print("bad first frame"); exit(1) }
let outW = a.count > 5 ? Int(a[5])! : 1920
let W = outW, H = Int((Double(outW) * Double(first.height) / Double(first.width)).rounded() / 2) * 2
let out = URL(fileURLWithPath: a[3]); try? FileManager.default.removeItem(at: out)
let writer = try! AVAssetWriter(outputURL: out, fileType: .mp4)
let vin = AVAssetWriterInput(mediaType: .video, outputSettings: [
    AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: W, AVVideoHeightKey: H,
    AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: (a.count > 6 ? Int(a[6])! : 20) * 1_000_000, AVVideoMaxKeyFrameIntervalKey: 60, AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel]])
vin.expectsMediaDataInRealTime = false
let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: vin, sourcePixelBufferAttributes: [
    kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32ARGB, kCVPixelBufferWidthKey as String: W, kCVPixelBufferHeightKey as String: H])
writer.add(vin)
// audio: decode the wav, re-encode as AAC
let asset = AVURLAsset(url: URL(fileURLWithPath: a[2]))
let atrack = asset.tracks(withMediaType: .audio)[0]
let reader = try! AVAssetReader(asset: asset)
let rout = AVAssetReaderTrackOutput(track: atrack, outputSettings: [AVFormatIDKey: kAudioFormatLinearPCM])
reader.add(rout)
let ain = AVAssetWriterInput(mediaType: .audio, outputSettings: [AVFormatIDKey: kAudioFormatMPEG4AAC, AVNumberOfChannelsKey: 2, AVSampleRateKey: 44100, AVEncoderBitRateKey: 320_000])
ain.expectsMediaDataInRealTime = false
writer.add(ain)
writer.startWriting(); reader.startReading(); writer.startSession(atSourceTime: .zero)

func buffer(_ img: CGImage) -> CVPixelBuffer {
    var pb: CVPixelBuffer?
    CVPixelBufferPoolCreatePixelBuffer(nil, adaptor.pixelBufferPool!, &pb)
    CVPixelBufferLockBaseAddress(pb!, [])
    let ctx = CGContext(data: CVPixelBufferGetBaseAddress(pb!), width: W, height: H, bitsPerComponent: 8,
                        bytesPerRow: CVPixelBufferGetBytesPerRow(pb!), space: CGColorSpaceCreateDeviceRGB(),
                        bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue)!
    ctx.interpolationQuality = .high
    ctx.draw(img, in: CGRect(x: 0, y: 0, width: W, height: H))
    CVPixelBufferUnlockBaseAddress(pb!, [])
    return pb!
}
let total = max(frames.last!.1, asset.duration.seconds)
let n = Int(total * Double(fps))
var fi = 0; var lastPath = ""; var lastBuf: CVPixelBuffer? = nil
var audioDone = false
var pending: CMSampleBuffer? = nil
// feed audio up to time t (the writer interleaves; starving one input deadlocks the other)
func feedAudio(upTo t: Double) {
    while !audioDone {
        if pending == nil { pending = rout.copyNextSampleBuffer(); if pending == nil { audioDone = true; ain.markAsFinished(); return } }
        if CMSampleBufferGetPresentationTimeStamp(pending!).seconds > t { return }
        if !ain.isReadyForMoreMediaData { return }
        ain.append(pending!); pending = nil
    }
}
for i in 0..<n {
    let t = Double(i) / Double(fps)
    while fi + 1 < frames.count && frames[fi + 1].1 <= t { fi += 1 }
    if frames[fi].0 != lastPath, let img = NSImage(contentsOfFile: frames[fi].0)?.cgImage(forProposedRect: nil, context: nil, hints: nil) {
        lastBuf = buffer(img); lastPath = frames[fi].0
    }
    while !vin.isReadyForMoreMediaData { feedAudio(upTo: t + 1.0); usleep(500) }
    adaptor.append(lastBuf!, withPresentationTime: CMTime(value: CMTimeValue(i), timescale: fps))
    feedAudio(upTo: t + 0.5)
    if i % (Int(fps) * 15) == 0 { print("video \(Int(t))s / \(Int(total))s") }
}
vin.markAsFinished()
while !audioDone { feedAudio(upTo: 1e9); usleep(500) }
let done = DispatchSemaphore(value: 0)
writer.finishWriting { done.signal() }
done.wait()
print(writer.status == .completed ? "wrote \(a[3]) (\(W)x\(H), \(fps) fps, \(Int(total)) s)" : "failed: \(String(describing: writer.error))")
