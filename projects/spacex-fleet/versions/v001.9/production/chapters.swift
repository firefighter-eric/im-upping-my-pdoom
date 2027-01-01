import Foundation
import AVFoundation

struct Table: Decodable {let fps:Double;let chapters:[Marker]}
struct Marker: Decodable {let frame:Int;let title:String}
let asset = AVURLAsset(url: URL(fileURLWithPath: CommandLine.arguments[1]))
let info = try JSONDecoder().decode(Table.self,from: Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[2])))
let list = try await asset.loadChapterMetadataGroups(bestMatchingPreferredLanguages: ["zh-Hans","zh","und","en"])
var results: [[String: Any]] = []
for group in list {
    var names:[String]=[]
    for tag in group.items where tag.commonKey == .commonKeyTitle {
        if let text = try await tag.load(.stringValue) { names.append(text) }
    }
    let start=group.timeRange.start.seconds
    let match = info.chapters.first { $0.title == names.first && abs(Double($0.frame)/info.fps-start)<0.001 }
    results.append(["titles":names,"start":start,"seconds":group.timeRange.duration.seconds,"match":match != nil])
}
let passed = list.count == info.chapters.count && results.allSatisfy { ($0["match"] as? Bool) == true }
let fields:[String:Any]=["verified":passed,"groups":results,"method":"AVURLAsset.loadChapterMetadataGroups"]
let blob=try JSONSerialization.data(withJSONObject:fields,options:[.prettyPrinted,.sortedKeys])
print(String(decoding:blob,as:UTF8.self))
if !passed{exit(1)}
