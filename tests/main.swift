// Run with scripts/test.sh
import Foundation

let t0 = Date(timeIntervalSince1970: 1_000_000)
func at(_ min: Double) -> Date { t0.addingTimeInterval(min * 60) }
let both: [Kind: Double] = [.stretch: 20 * 60, .water: 60 * 60]

func check(_ got: Schedule.Step, _ want: Schedule.Step, line: Int = #line) {
    guard got == want else { print("FAIL line \(line): got \(got), want \(want)"); exit(1) }
}
func check(_ ok: Bool, line: Int = #line) {
    guard ok else { print("FAIL line \(line)"); exit(1) }
}

var s = Schedule(now: t0)

// Sleeps until due, but never past the moment a break could start.
check(s.step(now: at(0), idle: 0, both), .wait(300))
check(s.step(now: at(18), idle: 0, both), .wait(120))
check(s.step(now: at(5), idle: 200, both), .wait(100))
check(s.step(now: at(5), idle: 299, both), .wait(15))
check(s.step(now: at(20), idle: 0, both), .show(.stretch))

// Holds a due card while nobody's there.
check(s.step(now: at(20), idle: 100, both), .wait(30))
check(s.step(now: at(20), idle: 400, both), .wait(60))

// Nothing on means no timer at all. One on works alone.
check(s.step(now: at(500), idle: 0, [:]), .off)
check(s.step(now: at(60), idle: 0, [.water: 3600]), .show(.water))

// Both due: longest overdue goes first, the other keeps its distance, and neither starves.
s.shown(.stretch, at: at(40))
check(s.step(now: at(60), idle: 0, both), .show(.stretch))
s.shown(.stretch, at: at(60))
check(s.step(now: at(61), idle: 0, both), .wait(240))
check(s.step(now: at(65), idle: 0, both), .show(.water))
s.shown(.water, at: at(65))
check(s.step(now: at(80), idle: 0, both), .show(.stretch))

// With both intervals shorter than they can be served, cards still alternate.
let fast: [Kind: Double] = [.stretch: 60, .water: 60]
var f = Schedule(now: t0), order: [Kind] = []
for m in stride(from: 1.0, through: 30, by: 1) {
    if case .show(let k) = f.step(now: at(m), idle: 0, fast) { f.shown(k, at: at(m)); order.append(k) }
}
check(order.count == 6 && Array(order.prefix(4)) == [.stretch, .water, .stretch, .water])

// Snooze means exactly that long, and is over once the card shows.
s.shown(.stretch, at: at(100))
s.snooze(.stretch, until: at(110))
check(s.due(.stretch, both) == at(110))
s.shown(.stretch, at: at(110))
check(s.due(.stretch, both) == at(130))

// A break restarts the stretch clock only.
let water = s.due(.water, both)
s.tookBreak(at: at(120))
check(s.due(.stretch, both) == at(140))
check(s.due(.water, both) == water)

// Changing an interval applies to the card already being waited for.
check(s.due(.stretch, [.stretch: 600]) == at(130))
check(s.due(.water, [.stretch: 600]) == nil)

// Settings written by hand can be partial or silly without breaking anything, and counts reset overnight.
let dir = FileManager.default.temporaryDirectory.appendingPathComponent("gobbo-test-\(UUID().uuidString)")
let store = Store(dir: dir, resources: dir)
check(store.config().intervals == [.stretch: 1200, .water: 3600])
try! Data(#"{"stretchMinutes": -5, "waterMinutes": 1e300, "remindWater": false}"#.utf8).write(to: store.configURL)
check(store.config().intervals == [.stretch: 60])
check(store.config().waterMinutes == 1440)
try! Data("not json".utf8).write(to: store.configURL)
check(store.config().intervals == [.stretch: 60])
store.countDone(.water)
store.countDone(.water)
store.countDone(.stretch)
check(store.doneToday(.water) == 2 && store.doneToday(.stretch) == 1)
var old = store.state()
old.countDay = Date().addingTimeInterval(-2 * 86400)
store.save(old)
check(store.doneToday(.water) == 0)
store.countDone(.water)
check(store.doneToday(.water) == 1 && store.doneToday(.stretch) == 0)

// Updates: only a readable answer counts, and an unpushed build isn't "up to date".
check(Updates.result(status: 200, Data(#"{"ahead_by":3,"behind_by":0}"#.utf8)) == .available(3))
check(Updates.result(status: 200, Data(#"{"ahead_by":0,"behind_by":1}"#.utf8)) == .current)
check(Updates.result(status: 404, Data()) == .unknownBuild)
check(Updates.result(status: 403, Data(#"{"message":"rate limit"}"#.utf8)) == .failed)
check(Updates.result(status: 200, Data("not json".utf8)) == .failed)

func release(_ tag: String) -> Updates.Result { Updates.release(status: 200, Data(#"{"tag_name":"\#(tag)"}"#.utf8), version: "0.9.0") }
check(release("v0.10.0") == .release("0.10.0", nil))
let withDMG = #"{"tag_name":"v1.0.0","assets":[{"name":"notes.txt","browser_download_url":"https://x/notes.txt"},{"name":"Gobbo-1.0.0.dmg","browser_download_url":"https://x/Gobbo-1.0.0.dmg"}]}"#
check(Updates.release(status: 200, Data(withDMG.utf8), version: "0.9.0") == .release("1.0.0", URL(string: "https://x/Gobbo-1.0.0.dmg")))
check(release("v0.9.0") == .current && release("0.8.5") == .current)
check(Updates.release(status: 404, Data(), version: "0.9.0") == .current)
check(Updates.release(status: 403, Data(), version: "0.9.0") == .failed)

print("all ok")
