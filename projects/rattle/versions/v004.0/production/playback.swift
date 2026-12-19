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
for target in [1.0, 4.5, 10.5, 13.2, 18.2, 23.8, 25.2, 28.5, 33, 36.7, 41.4, 44.2, 48.1, 53.1, 55.5, 60.4, 64.2, 67.23, 68.93, 73.3, 78.0, 82.4, 87.0, 90.93] {
    waitFor({at() >= target}, 15)
    times.append(at())
}
player.pause()
var tests = [[Double]]()
for t in [42.3, 3.1, 14.5, 32.4, 46.5, 20.2, 51.75, 38.96, 66.9, 82.2, 88.91] {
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
