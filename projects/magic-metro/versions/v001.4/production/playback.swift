import Foundation
import AVFoundation

// Read-only playback inspection, independent of the FFmpeg decoder.
let url = URL(fileURLWithPath: CommandLine.arguments[1])
let item = AVPlayerItem(url: url)
let player = AVPlayer(playerItem: item)
player.isMuted = true
func seconds() -> Double { player.currentTime().seconds }
func until(_ test: () -> Bool, _ timeout: Double) {
    let deadline = Date().addingTimeInterval(timeout)
    while !test() && Date() < deadline && item.error == nil {
        RunLoop.main.run(until: Date().addingTimeInterval(0.04))
    }
    if item.error != nil || !test() {
        print("Failed", seconds(), item.error?.localizedDescription ?? "timed out")
        exit(1)
    }
}
player.play()
until({item.status == .readyToPlay && seconds() > 0.06}, 12)
var checkpoints = [seconds()]
for target in [0.94, 8.7, 25, 39, 57.4, 75.5, 93.9, 104, 121, 136.5, 147, 157, 159.97] {
    until({seconds() >= target}, 30)
    checkpoints.append(seconds())
}
player.pause()
var seeks: [[Double]] = []
for t in [109.7, 4.26, 146.79, 81.8, 158.6] {
    player.seek(to: CMTime(seconds:t,preferredTimescale:600),toleranceBefore:.zero,toleranceAfter:.zero)
    until({abs(seconds()-t)<0.04},5)
    let at = seconds()
    player.play()
    until({seconds() > t + 0.52},5)
    player.pause()
    seeks.append([t,at,seconds()])
}
let errors = item.errorLog()?.events.count ?? 0
let result: [String:Any] = ["tool":"macOS AVFoundation AVPlayer", "muted":true,"rate":1.0,"checkpoints":checkpoints,"seeks":seeks,"errors":errors,"status":item.error == nil && errors == 0 ? "passed" : "failed"]
print(String(data:try JSONSerialization.data(withJSONObject:result,options:[.sortedKeys]),encoding:.utf8)!)
if item.error != nil || errors > 0 { exit(1) }
