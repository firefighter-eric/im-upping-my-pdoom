import AVFoundation
import Foundation

// Exercise the OS decoder at normal speed without changing system volume.
let item = AVPlayerItem(url: URL(fileURLWithPath: CommandLine.arguments[1]))
let player = AVPlayer(playerItem: item)
player.isMuted = true
func time() -> Double { player.currentTime().seconds }
func waitFor(_ ready: () -> Bool, timeout: Double = 8) {
    let deadline = Date().addingTimeInterval(timeout)
    while !ready() && item.error == nil && Date() < deadline {
        RunLoop.main.run(until: Date().addingTimeInterval(0.02))
    }
    if !ready() || item.error != nil {
        print(item.error?.localizedDescription ?? "No progress at \(time())")
        exit(1)
    }
}

player.play()
waitFor({ item.status == .readyToPlay && time() > 0.05 && item.duration.seconds.isFinite })
let duration = item.duration.seconds
guard abs(duration - 5837.0/60) < 0.001 else {
    print("Unexpected film duration \(duration)")
    exit(1)
}
var checkpoints = [time()]
// Play the intact take before any seek, including the entire music tail.
let frames = Array(stride(from: 120, through: 5760, by: 120)) + [5836]
for frame in frames {
    let target = Double(frame) / 60
    waitFor({ time() >= target })
    checkpoints.append(time())
}
waitFor({ time() >= duration - 0.001 && player.rate == 0 })
checkpoints.append(time())
player.pause()
var seeks: [[Double]] = []
struct Marker: Decodable { let frame: Int }
struct Timeline: Decodable { let chapters: [Marker] }
let source = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
let timeline = try JSONDecoder().decode(Timeline.self, from: Data(contentsOf: source.appendingPathComponent("data/chapters.json")))
let chapterTargets = timeline.chapters.map { Double($0.frame) / 60.0 }
let targets = chapterTargets + [1.85, 2.49, 7.29, 10.49, 15.28, 15.80, 17.29, 20.08, 24.89, 28.09, 28.48, 29.29, 33.29, 37.69, 42.89, 50.49, 54.12, 62.48, 64.07, 67.52, 68.30, 70.09, 72.90, 76.08, 79.29, 87.29, 91.68, 96.80, 0.14]
for target in targets {
    player.seek(to: CMTime(seconds: target, preferredTimescale: 600),
                toleranceBefore: .zero, toleranceAfter: .zero)
    waitFor({ abs(time() - target) < 0.017 })
    let start = time()
    player.play()
    waitFor({ time() >= start + 0.27 })
    player.pause()
    seeks.append([target, start, time()])
}
let errors: Int
if #available(macOS 27.0, *) {
    errors = await item.errorLog?.events.count ?? 0
} else {
    errors = item.errorLog()?.events.count ?? 0
}
let passed = item.error == nil && errors == 0
let result: [String: Any] = [
    "engine": "macOS AVPlayer", "muted": true, "rate": 1, "duration": duration,
    "checkpoints": checkpoints, "chapterTargets": chapterTargets, "seeks": seeks, "errors": errors,
    "status": passed ? "passed" : "failed", "date": ISO8601DateFormatter().string(from: Date())
]
let data = try JSONSerialization.data(withJSONObject: result, options: [.prettyPrinted, .sortedKeys])
print(String(decoding: data, as: UTF8.self))
if !passed { exit(1) }
