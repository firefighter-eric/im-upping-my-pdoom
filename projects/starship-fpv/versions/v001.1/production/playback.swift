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
guard abs(duration - 24) < 1.0 / 30 else {
    print("Unexpected preview duration \(duration)")
    exit(1)
}
var checkpoints = [time()]
for target in [1.0, 1.96, 2.12, 4.5, 7.0, 9.4, 11.0, 13.5, 15.2, 17.8, 20.2, 22.5, duration - 0.04] {
    waitFor({ time() >= target })
    checkpoints.append(time())
}
player.pause()
var seeks: [[Double]] = []
for target in [10.5, 1.8, 22.1, 6.0, 14.6] {
    player.seek(to: CMTime(seconds: target, preferredTimescale: 600),
                toleranceBefore: .zero, toleranceAfter: .zero)
    waitFor({ abs(time() - target) < 0.04 })
    let start = time()
    player.play()
    waitFor({ time() >= start + 0.48 })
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
    "checkpoints": checkpoints, "seeks": seeks, "errors": errors,
    "status": passed ? "passed" : "failed", "date": ISO8601DateFormatter().string(from: Date())
]
let data = try JSONSerialization.data(withJSONObject: result, options: [.prettyPrinted, .sortedKeys])
print(String(decoding: data, as: UTF8.self))
if !passed { exit(1) }
