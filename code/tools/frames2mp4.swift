// frames2mp4.swift: rebuild a screen recording from nine lives' film mode.
// reads frames.txt ("offset <sec>" then "<png path> <sec>" per frame), the take's wav,
// and writes an H.264 + AAC mp4 at a constant frame rate (each output frame shows the
// latest captured frame at that moment, so picture and sound stay in sync).
// usage: swiftc -O tools/frames2mp4.swift -o frames2mp4
//        ./frames2mp4 film/frames.txt take.wav out.mp4 [fps] [outWidth] [Mbps]
// frames are scaled (high-quality interpolation) to outWidth (default 1920) for youtube.
// uses only macOS AVFoundation, no ffmpeg needed.
import AVFoundation
import AppKit

let a = CommandLine.arguments
guard a.count >= 4 else { print("usage: frames2mp4 frames.txt audio.wav out.mp4 [fps]"); exit(1) }
let fps = a.count > 4 ? Int32(a[4])! : 30
// frame times in frames.txt count from when filming started; "offset" is how far
// into the wav that was. adding it puts every frame on the audio's clock.
var offset = 0.0
var frames: [(String, Double)] = []
for line in try! String(contentsOfFile: a[1]).split(separator: "\n") {
    let p = line.split(separator: " ")
    if p.count < 2 { continue }
    if p[0] == "offset" { offset = Double(p[1])!; continue }
    frames.append((String(p[0]), Double(p[1])! + offset))
}
// the first frame sets the aspect ratio of the output
guard let first = NSImage(contentsOfFile: frames[0].0)?.cgImage(forProposedRect: nil, context: nil, hints: nil) else { print("bad first frame"); exit(1) }
let outW = a.count > 5 ? Int(a[5])! : 1920
// keep the source aspect; round the height to an even number since H.264's
// 4:2:0 chroma needs even dimensions
let W = outW, H = Int((Double(outW) * Double(first.height) / Double(first.width)).rounded() / 2) * 2
// AVAssetWriter refuses to overwrite, so clear any earlier output first
let out = URL(fileURLWithPath: a[3]); try? FileManager.default.removeItem(at: out)
let writer = try! AVAssetWriter(outputURL: out, fileType: .mp4)
// video: bitrate in Mbps (default 20, generous for youtube's re-encode),
// a keyframe at least every 60 frames (2 s at 30 fps) so seeking stays quick
let vin = AVAssetWriterInput(mediaType: .video, outputSettings: [
    AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: W, AVVideoHeightKey: H,
    AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: (a.count > 6 ? Int(a[6])! : 20) * 1_000_000, AVVideoMaxKeyFrameIntervalKey: 60, AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel]])
// offline encode: the writer may make us wait (isReadyForMoreMediaData) rather
// than drop samples to keep up
vin.expectsMediaDataInRealTime = false
// the adaptor hands out pooled pixel buffers. 32ARGB matches the CGContext in
// buffer() below (alpha byte first, ignored)
let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: vin, sourcePixelBufferAttributes: [
    kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32ARGB, kCVPixelBufferWidthKey as String: W, kCVPixelBufferHeightKey as String: H])
writer.add(vin)
// audio: decode the wav, re-encode as AAC
let asset = AVURLAsset(url: URL(fileURLWithPath: a[2]))
let atrack = asset.tracks(withMediaType: .audio)[0]
let reader = try! AVAssetReader(asset: asset)
// ask the reader for plain PCM so the writer can encode it to AAC itself
let rout = AVAssetReaderTrackOutput(track: atrack, outputSettings: [AVFormatIDKey: kAudioFormatLinearPCM])
reader.add(rout)
let ain = AVAssetWriterInput(mediaType: .audio, outputSettings: [AVFormatIDKey: kAudioFormatMPEG4AAC, AVNumberOfChannelsKey: 2, AVSampleRateKey: 44100, AVEncoderBitRateKey: 320_000])
ain.expectsMediaDataInRealTime = false
writer.add(ain)
// the session starts at 0: video frame i is stamped i / fps and audio keeps the
// wav's own timestamps, so both share one timeline from the first sample
writer.startWriting(); reader.startReading(); writer.startSession(atSourceTime: .zero)

// draw one captured frame, scaled to W x H, into a pixel buffer from the
// adaptor's pool. the pool only exists after startWriting(), which is why this
// is never called before that line. drawing through CGContext does the resize
// and the pixel-format conversion in one step.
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
// run to whichever ends later, the picture or the sound, so neither gets cut
let total = max(frames.last!.1, asset.duration.seconds)
let n = Int(total * Double(fps))
var fi = 0; var lastPath = ""; var lastBuf: CVPixelBuffer? = nil
var audioDone = false
// an audio buffer already read but not yet appended. a reader can't un-read,
// so a buffer that starts past t waits here for the next call.
var pending: CMSampleBuffer? = nil
// feed audio up to time t (the writer interleaves; starving one input deadlocks the other).
// AVAssetWriter writes the two tracks interleaved in time, so it stops taking
// video once video gets too far ahead of audio, and vice versa. feeding audio
// in small steps alongside the video keeps both inputs ready.
func feedAudio(upTo t: Double) {
    while !audioDone {
        if pending == nil { pending = rout.copyNextSampleBuffer(); if pending == nil { audioDone = true; ain.markAsFinished(); return } }
        if CMSampleBufferGetPresentationTimeStamp(pending!).seconds > t { return }
        // audio is full for now: return and let video catch up
        if !ain.isReadyForMoreMediaData { return }
        ain.append(pending!); pending = nil
    }
}
// constant frame rate retiming: the captured frames arrive at uneven times
// (whatever the renderer managed), but the mp4 gets exactly fps frames per second.
// each output frame shows the newest capture at or before its time, so slow
// stretches repeat a frame and fast ones skip, and nothing drifts from the audio.
for i in 0..<n {
    let t = Double(i) / Double(fps)
    while fi + 1 < frames.count && frames[fi + 1].1 <= t { fi += 1 }
    // only decode and scale a png when the frame actually changes; repeats reuse the buffer
    if frames[fi].0 != lastPath, let img = NSImage(contentsOfFile: frames[fi].0)?.cgImage(forProposedRect: nil, context: nil, hints: nil) {
        lastBuf = buffer(img); lastPath = frames[fi].0
    }
    // if video is blocked, the writer is usually waiting for audio to catch up, so
    // push audio up to a second ahead instead of spinning
    while !vin.isReadyForMoreMediaData { feedAudio(upTo: t + 1.0); usleep(500) }
    adaptor.append(lastBuf!, withPresentationTime: CMTime(value: CMTimeValue(i), timescale: fps))
    // keep audio half a second ahead of video so it never becomes the bottleneck
    feedAudio(upTo: t + 0.5)
    // progress every 15 s of output
    if i % (Int(fps) * 15) == 0 { print("video \(Int(t))s / \(Int(total))s") }
}
vin.markAsFinished()
// drain the last of the audio (the loop above only fed it half a second ahead)
while !audioDone { feedAudio(upTo: 1e9); usleep(500) }
// finishWriting completes on another thread; block here so the script doesn't exit first
let done = DispatchSemaphore(value: 0)
writer.finishWriting { done.signal() }
done.wait()
print(writer.status == .completed ? "wrote \(a[3]) (\(W)x\(H), \(fps) fps, \(Int(total)) s)" : "failed: \(String(describing: writer.error))")
