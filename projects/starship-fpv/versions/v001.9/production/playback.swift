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
guard abs(duration - (closing ? 10 : 50)) < 1.0 / 60 else {
    print("Unexpected preview duration \(duration)")
    exit(1)
}
var checkpoints = [time()]
// Visit each orbit at entry, midpoint and exit, then play through the pullback.
let frames = closing ? [60, 120, 174, 240, 300, 360, 420, 465, 540, 598] :
    [60, 180, 360, 555, 750, 850, 950, 1145, 1340, 1382, 1450, 1630, 1735, 1870, 1988, 2050, 2130, 2325, 2520, 2574, 2640, 2760, 2850, 2930, 2998]
for frame in frames {
    let target = Double(frame) / 60
    waitFor({ time() >= target })
    checkpoints.append(time())
}
player.pause()
var seeks: [[Double]] = []
let targets = closing ? [7.65, 2.72, 9.05, 0.25] : [42.7, 9.25, 22.85, 28.9, 49.1, 33.8, 2.0]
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
