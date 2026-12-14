import Foundation

/// One Apple-decoded metric record (a JSON .log file written by macOS's uarpd).
struct Record {
    let event: String
    let date: Date
    let fields: [String: Any]

    func int(_ key: String) -> Int? { (fields[key] as? NSNumber)?.intValue }
    func string(_ key: String) -> String? { fields[key] as? String }
}

enum Part: String, CaseIterable, Identifiable {
    case left = "Left", right = "Right", chargingCase = "Case"
    var id: String { rawValue }
    var symbol: String {
        switch self {
        case .left: "airpodpro.left"
        case .right: "airpodpro.right"
        case .chargingCase: "airpodspro.chargingcase.wireless.fill"
        }
    }
    var isCase: Bool { self == .chargingCase }
}

struct HistoryPoint: Identifiable {
    let id = UUID()
    let date: Date
    let day: Int
    let mAh: Int
    let cycles: Int
}

struct Health {
    let part: Part
    let record: Record

    var capacity: Int { record.int("capacity_mAh") ?? 0 }
    var cycles: Int { record.int("cycle_count") ?? 0 }
    var daysInUse: Int { record.int("time_in_field_days") ?? 0 }

    /// The checkpoints (day in use, mAh, cycles) the battery keeps for its whole life, plus today's
    /// reading, placed on the calendar by counting back from the record's date.
    var history: [HistoryPoint] {
        var pts: [(Int, Int, Int)] = (0..<6).compactMap { i in
            guard let mAh = record.int("milestone_capacity_mAh_\(i)"), mAh > 0 else { return nil }
            return (record.int("milestone_time_in_field_timestamp_days_\(i)") ?? 0, mAh,
                    record.int("milestone_cycle_count_at_capacity_\(i)") ?? 0)
        }
        pts.append((daysInUse, capacity, cycles))
        return pts.sorted { $0.0 < $1.0 }.map { day, mAh, cyc in
            HistoryPoint(date: record.date.addingTimeInterval(Double(day - daysInUse) * 86400), day: day, mAh: mAh, cycles: cyc)
        }
    }
    var firstUse: Date { record.date.addingTimeInterval(-Double(daysInUse) * 86400) }
    var best: Int { max(capacity, history.map(\.mAh).max() ?? 0) }
    /// The case reports one fixed capacity, so a percentage would mean nothing.
    var percent: Int? {
        if part.isCase || best == 0 { return nil }
        return Int((Double(capacity) / Double(best) * 100).rounded())
    }
}

/// One set of AirPods (two buds and a case).
struct Device: Identifiable {
    let id: String
    var name: String
    var models: Set<String> = []
    var health: [Part: Health] = [:]
    var records: [(title: String, record: Record)] = []
    var updated: Date? { health.values.map(\.record.date).max() }
}

@MainActor
final class Store: ObservableObject {
    /// Where the background copy job mirrors uarpd's root-only records. Uses the real home folder,
    /// not a sandbox container, since System Settings may host the pane in a restricted process.
    nonisolated static let defaultDir: URL = {
        let home = getpwuid(getuid()).flatMap { String(validatingCString: $0.pointee.pw_dir) } ?? NSHomeDirectory()
        return URL(fileURLWithPath: home).appendingPathComponent("Library/Application Support/AirPodsHealth")
    }()

    let dir: URL
    @Published var devices: [Device] = []
    @Published var problem: String?

    init(dir: URL = Store.defaultDir) { self.dir = dir; reload(); seen = signature() }

    /// Changes whenever the copy job writes: devices.json is rewritten each run, and a folder's
    /// modified date moves when a new record file lands in it.
    private func signature() -> [Date] {
        let metrics = dir.appendingPathComponent("metrics").resolvingSymlinksInPath()
        let paths = [dir.appendingPathComponent("devices.json"), metrics,
                     metrics.appendingPathComponent("com.apple.Bluetooth.AccessoryBatteryHealthV4Metric"),
                     metrics.appendingPathComponent("com.apple.Bluetooth.AccessoryCase.healthV3Metric")]
        return paths.map { (try? $0.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .distantPast }
    }

    private var seen: [Date] = []
    private var timer: Timer?

    /// System Settings can keep the pane open for days, so check for new records every 15 s
    /// instead of only reloading when the pane is opened.
    func startWatching() {
        guard timer == nil else { return }
        timer = Timer.scheduledTimer(withTimeInterval: 15, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                let now = self.signature()
                if now != self.seen { self.seen = now; self.reload() }
            }
        }
    }

    func stopWatching() { timer?.invalidate(); timer = nil }

    /// serial -> (device id, device name, part), from `system_profiler SPBluetoothDataType -json`
    /// saved by the copy job as devices.json.
    private func pairedDevices() -> [String: (String, String, Part)] {
        guard let data = try? Data(contentsOf: dir.appendingPathComponent("devices.json")),
              let root = try? JSONSerialization.jsonObject(with: data) else { return [:] }
        var map: [String: (String, String, Part)] = [:]
        func walk(_ o: Any) {
            if let d = o as? [String: Any] {
                for (name, v) in d {
                    if let info = v as? [String: Any], let l = info["device_serialNumberLeft"] as? String {
                        let id = (info["device_serialNumber"] as? String) ?? l
                        map[l] = (id, name, .left)
                        if let r = info["device_serialNumberRight"] as? String { map[r] = (id, name, .right) }
                        if let c = info["device_serialNumber"] as? String { map[c] = (id, name, .chargingCase) }
                    } else { walk(v) }
                }
            } else if let a = o as? [Any] { a.forEach(walk) }
        }
        walk(root)
        return map
    }

    func reload() {
        let fm = FileManager.default
        let metrics = dir.appendingPathComponent("metrics").resolvingSymlinksInPath()
        guard let folders = try? fm.contentsOfDirectory(at: metrics, includingPropertiesForKeys: nil) else {
            devices = []
            problem = "No records yet. Install the background copy job, then connect your AirPods to this Mac."
            return
        }
        let paired = pairedDevices()
        var devices: [String: Device] = [:]

        for folder in folders {
            let event = folder.lastPathComponent
            let short = event.replacingOccurrences(of: "com.apple.Bluetooth.", with: "")
            // File names look like <model>-<part serial>-<yyyy-MM-dd-HH-mm-ss>-<event>.log.
            // Only the newest file per part serial is read.
            var newest: [String: (URL, Date, String)] = [:]
            for url in (try? fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [] {
                let bits = url.lastPathComponent.split(separator: "-", maxSplits: 2).map(String.init)
                guard bits.count == 3 else { continue }
                let date = Store.date(in: bits[2])
                if let have = newest[bits[1]], have.1 >= date { continue }
                newest[bits[1]] = (url, date, bits[0])
            }
            for (serial, (url, date, model)) in newest {
                guard let data = try? Data(contentsOf: url),
                      let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { continue }
                let rec = Record(event: event, date: date, fields: obj)
                let known = paired[serial]
                let part: Part = known?.2 ?? (event.contains("AccessoryCase.") ? .chargingCase
                                              : rec.int("bud_side") == 2 ? .left : .right)
                // Parts this Mac doesn't know get grouped by model number.
                let id = known?.0 ?? "model-\(model)"
                var dev = devices[id] ?? Device(id: id, name: known?.1 ?? "AirPods (\(model))")
                dev.models.insert(model)
                dev.records.append((title: part.isCase ? short : "\(short) (\(part.rawValue))", record: rec))
                if event.contains("BatteryHealth") && !part.isCase && (dev.health[part]?.record.date ?? .distantPast) < date {
                    dev.health[part] = Health(part: part, record: rec)
                }
                if event.hasSuffix("AccessoryCase.healthV3Metric") && (dev.health[.chargingCase]?.record.date ?? .distantPast) < date {
                    dev.health[.chargingCase] = Health(part: .chargingCase, record: rec)
                }
                devices[id] = dev
            }
        }
        self.devices = devices.values
            .map { var d = $0; d.records.sort { $0.title < $1.title }; return d }
            .filter { !$0.health.isEmpty }
            .sorted { ($0.updated ?? .distantPast) > ($1.updated ?? .distantPast) }
        problem = self.devices.isEmpty ? "No battery health records found yet. Connect your AirPods to this Mac and wait a minute." : nil
    }

    private static let stamp = try! NSRegularExpression(pattern: #"\d{4}-\d\d-\d\d-\d\d-\d\d-\d\d"#)
    private static let parser: DateFormatter = {
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd-HH-mm-ss"; f.locale = Locale(identifier: "en_US_POSIX"); return f
    }()
    static func date(in name: String) -> Date {
        let range = NSRange(name.startIndex..., in: name)
        guard let m = stamp.firstMatch(in: name, range: range), let r = Range(m.range, in: name) else { return .distantPast }
        return parser.date(from: String(name[r])) ?? .distantPast
    }
}
