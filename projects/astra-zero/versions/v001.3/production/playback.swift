import Foundation
import AVFoundation

let item = AVPlayerItem(url: URL(fileURLWithPath: CommandLine.arguments[1]))
let player = AVPlayer(playerItem: item)
player.isMuted = true
func at() -> Double { player.currentTime().seconds }
func waitFor(_ ready: () -> Bool, _ seconds: Double = 8.0) {
    let deadline = Date().addingTimeInterval(seconds)
    while item.error == nil && Date() < deadline && !ready() {
        RunLoop.main.run(until: Date().addingTimeInterval(0.025))
    }
    if item.error != nil || !ready() {
        print(item.error?.localizedDescription ?? "No progress at \(at())")
        exit(1)
    }
}
player.play()
waitFor({item.status == .readyToPlay && at() > 0.08})
var times = [at()]
for target in [0.9, 7.0, 15.95, 16.25, 23.8, 31.94, 32.3, 35.56, 40.3, 43.24, 47.7, 55.0, 62.99, 71.6, 78.71, 85.2, 94.33, 102.5, 109.5, 117.6, 122.4, 126.6, 129.94] {
    waitFor({at() >= target}, 15)
    times.append(at())
}
player.pause()
var tests = [[Double]]()
for t in [125.7, 7.6, 43.12, 74.65, 86.4, 105.96, 117.84, 39.1] {
    player.seek(to: CMTime(seconds:t,preferredTimescale:600), toleranceBefore:.zero, toleranceAfter:.zero)
    waitFor({abs(at()-t) < 0.04})
    let start = at()
    player.play()
    waitFor({at() > start + 0.42})
    player.pause()
    tests.append([t,start,at()])
}
let errors = item.errorLog()?.events.count ?? 0
let result: [String: Any] = ["engine":"macOS AVPlayer", "muted":true,"rate":1,"observed":times,"seeks":tests,"errorCount":errors]
print(String(decoding:try JSONSerialization.data(withJSONObject:result,options:[.prettyPrinted,.sortedKeys]),as:UTF8.self))
if errors > 0 || item.error != nil {exit(1)}
