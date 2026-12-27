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
let closing = CommandLine.arguments.contains("--closing")
guard abs(duration - (closing ? 21.9 : 57.9)) < 1.0 / 60 else {
    print("Unexpected preview duration \(duration)")
    exit(1)
}
var checkpoints = [time()]
// Visit each orbit at entry, midpoint and exit, then play through the pullback.
let frames = closing ? [44, 134, 208, 280, 316, 328, 372, 429, 578, 644, 1145, 1270, 1312] :
    [60, 180, 299, 300, 358, 494, 660, 715, 904, 985, 1115, 1314, 1510, 1552, 1640, 1800, 1932, 2100, 2250, 2294, 2360, 2476, 2487, 2545, 2555, 2750, 2804, 2920, 3120, 3305, 3400, 3430, 3472]
for frame in frames {
    let target = Double(frame) / 60
    waitFor({ time() >= target })
    checkpoints.append(time())
}
player.pause()
var seeks: [[Double]] = []
let targets = closing ? [2.2, 5.28, 9.66, 20.92] : [41.32, 42.51, 46.72, 11.02, 25.8, 32.19, 57.05, 4.92, 55.0, 2.0]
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
