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
guard abs(duration - 4319.0/30) < 0.001 else {
    print("Unexpected film duration \(duration)")
    exit(1)
}
var checkpoints = [time()]
// Play the intact take before any seek, including the entire music tail.
let frames = Array(stride(from: 60, through: 4260, by: 60)) + [4318]
for frame in frames {
    let target = Double(frame) / 30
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
let chapterTargets = timeline.chapters.map { Double($0.frame) / 30.0 }
let targets = chapterTargets + [1.62, 5.62, 14.89, 18.18, 35.34, 38.64, 39.49, 41.16, 47.3, 56.39, 63.64, 65.37, 74.4, 77.15, 82.81, 85.72, 86.48, 87.12, 90.9, 91.59, 99.62, 107.75, 119.72, 121.87, 126.57, 130.0, 137.98, 143.14, 0.14]
for target in targets {
    player.seek(to: CMTime(seconds: target, preferredTimescale: 600),
                toleranceBefore: .zero, toleranceAfter: .zero)
    waitFor({ abs(time() - target) < 0.04 })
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
