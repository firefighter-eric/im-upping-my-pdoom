import AVFoundation
import Foundation

// Run on one or more 120-frame renders. Each file gets a new decoder.
// Muting the player leaves the system output and volume settings untouched.
let paths = CommandLine.arguments.dropFirst()
guard !paths.isEmpty else {
    FileHandle.standardError.write(Data("Supply one or more movie paths.\n".utf8))
    exit(2)
}
var reports = [[String: Any]]()
for path in paths {
    let url = URL(fileURLWithPath: path)
    let item = AVPlayerItem(url: url)
    let player = AVPlayer(playerItem: item)
    player.isMuted = true
    func time() -> Double { player.currentTime().seconds }
    func waitFor(_ ready: () -> Bool, timeout: Double = 8) {
        let deadline = Date().addingTimeInterval(timeout)
        while !ready() && item.error == nil && Date() < deadline {
            RunLoop.main.run(until: Date().addingTimeInterval(0.01))
        }
        if !ready() || item.error != nil {
            let message = item.error?.localizedDescription ?? "No progress at \(time())"
            FileHandle.standardError.write(Data("\(url.lastPathComponent) \(message)\n".utf8))
            exit(1)
        }
    }
    player.play()
    waitFor({ item.status == .readyToPlay && time() > 0.04 && item.duration.seconds.isFinite })
    let duration = item.duration.seconds
    guard abs(duration - 2) < 1.0 / 60 else {
        FileHandle.standardError.write(Data("Unexpected duration \(duration)\n".utf8))
        exit(1)
    }
    var checkpoints = [time()]
    for frame in [15, 30, 60, 90, 108, 119] {
        let target = Double(frame) / 60
        waitFor({ time() >= target })
        checkpoints.append(time())
    }
    player.pause()
    var seeks = [[Double]]()
    for frame in [25, 85, 50] {
        let target = Double(frame) / 60
        player.seek(to: CMTime(value: CMTimeValue(frame), timescale: 60),
                    toleranceBefore: .zero, toleranceAfter: .zero)
        waitFor({ abs(time() - target) < 0.025 })
        let start = time()
        player.play()
        waitFor({ time() >= start + 0.25 })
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
    reports.append([
        "file": url.lastPathComponent, "engine": "macOS AVPlayer",
        "muted": true, "rate": 1, "duration": duration, "checkpoints": checkpoints,
        "seeks": seeks, "errors": errors, "status": passed ? "passed" : "failed",
        "date": ISO8601DateFormatter().string(from: Date())
    ])
    player.replaceCurrentItem(with: nil)
}
let data = try JSONSerialization.data(withJSONObject: reports, options: [.prettyPrinted, .sortedKeys])
print(String(decoding: data, as: UTF8.self))
if reports.contains(where: { $0["status"] as? String != "passed" }) { exit(1) }
