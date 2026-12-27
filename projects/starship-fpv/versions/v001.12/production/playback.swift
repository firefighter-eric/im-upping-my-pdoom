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
guard abs(duration - 57.9) < 1.0 / 60 else {
    print("Unexpected preview duration \(duration)")
    exit(1)
}
var checkpoints = [time()]
// Check both closest passes, both engine cutoffs and the last musical attack.
let frames = [60, 180, 299, 300, 358, 494, 660, 715, 904, 985, 1115,
    1260, 1336, 1400, 1510, 1552, 1600, 1800, 1932, 2100, 2250, 2294,
    2360, 2476, 2487, 2545, 2565, 2610, 2750, 2804, 2860, 2920, 3120, 3305, 3400, 3430, 3472]
for frame in frames {
    let target = Double(frame) / 60
    waitFor({ time() >= target })
    checkpoints.append(time())
}
player.pause()
var seeks: [[Double]] = []
let targets = [42.52, 21.99, 25.70, 46.56, 16.37, 39.05, 41.14, 32.19, 57.05, 4.92, 55.0, 2.0]
for target in targets {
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
