import SwiftUI
import Charts

/// The pane's content. Built only from plain SwiftUI shapes and text (no AppKit-backed controls),
/// so the snapshot tool can render it to a PNG for checking.
struct HealthView: View {
    @ObservedObject var store: Store
    @State private var deviceID: String?
    @State private var showAdvanced: Bool
    @State private var part: Part = .left
    @State private var open: Set<String> = []

    init(store: Store, showAdvanced: Bool = false) {
        self.store = store
        _showAdvanced = State(initialValue: showAdvanced)
    }

    private var device: Device? { store.devices.first { $0.id == deviceID } ?? store.devices.first }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            header
            if store.devices.count > 1 { devicePicker }
            if let problem = store.problem {
                Box { Text(problem).foregroundStyle(.secondary).padding(14).frame(maxWidth: .infinity, alignment: .leading) }
            }
            if let device {
                summary(device)
                lifeChart(device)
                advancedToggle
                if showAdvanced { advanced(device) }
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Header and device picker

    private var header: some View {
        HStack(spacing: 12) {
            Image(systemName: "airpodspro").font(.system(size: 34)).foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 2) {
                Text(device?.name ?? "AirPods").font(.title2.weight(.semibold))
                if let d = device?.updated {
                    Text("Last reading \(d.formatted(.relative(presentation: .named)))").font(.callout).foregroundStyle(.secondary)
                }
            }
            Spacer()
            Button { store.reload() } label: {
                Image(systemName: "arrow.clockwise").padding(6).background(Circle().fill(.quaternary))
            }
            .buttonStyle(.plain).help("Reload records")
        }
    }

    private var devicePicker: some View {
        HStack(spacing: 6) {
            ForEach(store.devices) { d in
                Pill(title: d.name, selected: d.id == device?.id) { deviceID = d.id }
            }
        }
    }

    // MARK: Summary (the "Battery Health" page)

    private func summary(_ device: Device) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Battery Health").font(.headline)
            Box {
                ForEach(Array(Part.allCases.enumerated()), id: \.1) { i, p in
                    if i > 0 { Divider().padding(.leading, 44) }
                    if let h = device.health[p] { PartRow(health: h) } else { MissingRow(part: p) }
                }
            }
            Text("Maximum capacity compares each battery's capacity today with the best it has recorded. Apple replaces AirPods batteries below 80%. The case reports a fixed capacity, so only its cycle count is shown.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: Life history chart

    private func lifeChart(_ device: Device) -> some View {
        let buds = [Part.left, .right].compactMap { device.health[$0] }
        return VStack(alignment: .leading, spacing: 6) {
            Text("Capacity History").font(.headline)
            Box {
                Chart {
                    ForEach(buds, id: \.part) { h in
                        ForEach(h.history) { pt in
                            LineMark(x: .value("Date", pt.date), y: .value("Capacity", Double(pt.mAh) / Double(h.best) * 100))
                                .foregroundStyle(by: .value("Part", h.part.rawValue))
                                .interpolationMethod(.monotone)
                            PointMark(x: .value("Date", pt.date), y: .value("Capacity", Double(pt.mAh) / Double(h.best) * 100))
                                .foregroundStyle(by: .value("Part", h.part.rawValue))
                                .symbolSize(24)
                        }
                    }
                    if let c = device.health[.chargingCase] {
                        RuleMark(x: .value("Case first used", c.firstUse))
                            .foregroundStyle(.gray.opacity(0.5))
                            .lineStyle(StrokeStyle(lineWidth: 1, dash: [2, 3]))
                            .annotation(position: .top, alignment: .leading) { Text("Case").font(.caption2).foregroundStyle(.secondary) }
                    }
                    RuleMark(y: .value("Service line", 80))
                        .foregroundStyle(.orange.opacity(0.7))
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
                        .annotation(position: .bottom, alignment: .trailing) { Text("80%").font(.caption2).foregroundStyle(.orange) }
                }
                .chartForegroundStyleScale(["Left": Color.blue, "Right": Color.green])
                .chartYScale(domain: 0...105)
                .chartYAxis { AxisMarks(values: [0, 20, 40, 60, 80, 100]) { v in
                    AxisGridLine(); AxisValueLabel { Text("\(v.as(Int.self) ?? 0)%") }
                } }
                .frame(height: 180)
                .padding(14)
            }
            Text("Each battery saves a few capacity checkpoints over its life. Lines start when that part was first used.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: Advanced

    private var advancedToggle: some View {
        Button { withAnimation(.easeInOut(duration: 0.2)) { showAdvanced.toggle() } } label: {
            HStack(spacing: 4) {
                Text(showAdvanced ? "Hide Advanced" : "Show Advanced")
                Image(systemName: "chevron.right").rotationEffect(.degrees(showAdvanced ? 90 : 0))
            }
            .foregroundStyle(Color.accentColor)
        }
        .buttonStyle(.plain)
    }

    private func advanced(_ device: Device) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 6) {
                ForEach(Part.allCases) { p in Pill(title: p.rawValue, selected: p == part) { part = p } }
            }
            if let h = device.health[part] {
                AdvancedDetail(health: h)
            } else {
                Box { Text("No health record for this part yet.").foregroundStyle(.secondary).padding(14) }
            }
            allRecords(device)
        }
    }

    private func allRecords(_ device: Device) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("All Records").font(.headline)
            Text("The newest copy of every report these AirPods send. Field names are Apple's.")
                .font(.caption).foregroundStyle(.secondary)
            Box {
                ForEach(Array(device.records.enumerated()), id: \.offset) { i, item in
                    if i > 0 { Divider().padding(.leading, 12) }
                    let isOpen = open.contains(item.title)
                    Button {
                        if isOpen { open.remove(item.title) } else { open.insert(item.title) }
                    } label: {
                        HStack {
                            Image(systemName: "chevron.right").font(.caption).rotationEffect(.degrees(isOpen ? 90 : 0))
                            Text(item.title)
                            Spacer()
                            Text(item.record.date.formatted(date: .abbreviated, time: .shortened)).foregroundStyle(.secondary)
                        }
                        .contentShape(Rectangle())
                        .padding(.horizontal, 12).padding(.vertical, 7)
                    }
                    .buttonStyle(.plain)
                    if isOpen { FieldList(record: item.record) }
                }
            }
        }
    }
}

// MARK: Rows

private struct PartRow: View {
    let health: Health
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: health.part.symbol).font(.title2).frame(width: 24).foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .firstTextBaseline) {
                    Text(health.part.isCase ? "Case" : "\(health.part.rawValue) Bud").font(.body.weight(.medium))
                    Spacer()
                    if let pct = health.percent {
                        Text("\(pct)%").font(.title3.weight(.semibold).monospacedDigit())
                    }
                }
                if let pct = health.percent { Bar(fraction: Double(pct) / 100, warn: pct < 80) }
                HStack {
                    Text(health.percent == nil ? "\(health.cycles.formatted()) charge cycles"
                                               : "Maximum capacity · \(health.cycles.formatted()) cycles")
                    Spacer()
                    Text(status).foregroundStyle(health.percent.map { $0 < 80 } == true ? .orange : .secondary)
                }
                .font(.callout).foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 10)
    }
    private var status: String {
        guard let pct = health.percent else { return "\(health.daysInUse.formatted()) days in use" }
        return pct >= 80 ? "Normal" : "Service recommended"
    }
}

private struct MissingRow: View {
    let part: Part
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: part.symbol).font(.title2).frame(width: 24).foregroundStyle(.tertiary)
            Text(part.isCase ? "Case" : "\(part.rawValue) Bud")
            Spacer()
            Text("No reading yet").foregroundStyle(.secondary)
        }
        .padding(.horizontal, 12).padding(.vertical, 10)
    }
}

private struct AdvancedDetail: View {
    let health: Health
    private var r: Record { health.record }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            section("Capacity", [
                ("Capacity now", mAh("capacity_mAh")),
                ("Best recorded", "\(health.best) mAh"),
                ("First used", health.firstUse.formatted(date: .abbreviated, time: .omitted)),
                ("Days in use", num("time_in_field_days")),
            ] + (r.int("resistance_mohms").map { $0 > 0 ? [("Internal resistance", "\($0) mΩ")] : [] } ?? []))
            if !health.part.isCase { cyclesChart }
            section("Usage", [
                ("Charge cycles", num("cycle_count")),
                ("Powered on", dur("total_time_s")),
                ("Time charging", dur("time_charging_total_s")),
                ("Topping off at full", dur("time_charging_topOff_s")),
                ("Wireless charging", dur("time_charging_wireless_total_s")),
            ] + (r.int("timeAbove95_h").map { [("Time above 95%", "\($0.formatted()) h")] } ?? []))
            section("Temperature", [
                ("Battery highest", temp("temp_batt_max_C")),
                ("Battery average", temp("temp_batt_avg_C")),
                ("Battery lowest", temp("temp_batt_min_C")),
                ("Chip highest", peak("temp_sip_max_C")),
                ("Board highest", peak("temp_mlb_max_C")),
            ])
            section("Power", [
                ("Voltage range", range("voltage_min_mV", "voltage_max_mV", "mV")),
                ("Peak charging current", unit("ibatt_chg_max_mA", "mA")),
                ("Peak drain current", unit("ibatt_dschg_max_mA", "mA")),
                ("Brownouts", num("brownout_count")),
            ])
            if let ver = r.string("sw_version") { section("Firmware", [("Version", ver)]) }
        }
    }

    private var cyclesChart: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Cycles Over Life").font(.headline)
            Box {
                Chart(health.history) { pt in
                    AreaMark(x: .value("Date", pt.date), y: .value("Cycles", pt.cycles))
                        .foregroundStyle(.blue.opacity(0.15))
                    LineMark(x: .value("Date", pt.date), y: .value("Cycles", pt.cycles))
                    PointMark(x: .value("Date", pt.date), y: .value("Cycles", pt.cycles)).symbolSize(20)
                }
                .frame(height: 130).padding(14)
            }
        }
    }

    private func section(_ title: String, _ rows: [(String, String)]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.headline)
            Box {
                ForEach(Array(rows.enumerated()), id: \.offset) { i, row in
                    if i > 0 { Divider().padding(.leading, 12) }
                    HStack { Text(row.0); Spacer(); Text(row.1).foregroundStyle(.secondary).monospacedDigit() }
                        .padding(.horizontal, 12).padding(.vertical, 7)
                }
            }
        }
    }

    private func num(_ k: String) -> String { r.int(k).map { $0.formatted() } ?? "—" }
    private func mAh(_ k: String) -> String { unit(k, "mAh") }
    private func unit(_ k: String, _ u: String) -> String { r.int(k).map { "\($0.formatted()) \(u)" } ?? "—" }
    private func temp(_ k: String) -> String { r.int(k).map { "\($0) °C" } ?? "—" }
    /// A peak of exactly 0 °C means the sensor never logged one.
    private func peak(_ k: String) -> String { r.int(k).map { $0 == 0 ? "—" : "\($0) °C" } ?? "—" }
    private func range(_ lo: String, _ hi: String, _ u: String) -> String {
        guard let a = r.int(lo), let b = r.int(hi) else { return "—" }
        return "\(a.formatted())–\(b.formatted()) \(u)"
    }
    private func dur(_ k: String) -> String {
        guard let s = r.int(k) else { return "—" }
        if s >= 2 * 86400 { return "\((s / 86400).formatted()) days" }
        if s >= 3600 { return "\(s / 3600) h" }
        return "\(s / 60) min"
    }
}

private struct FieldList: View {
    let record: Record
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach(record.fields.keys.sorted(), id: \.self) { k in
                HStack(alignment: .top) {
                    Text(k).foregroundStyle(.secondary)
                    Spacer(minLength: 12)
                    Text(value(record.fields[k])).textSelection(.enabled)
                }
            }
        }
        .font(.system(.caption, design: .monospaced))
        .padding(.horizontal, 32).padding(.bottom, 10)
    }
    private func value(_ v: Any?) -> String {
        switch v {
        case let n as NSNumber: n.stringValue
        case let s as String: s
        case nil: "—"
        default: String(describing: v!)
        }
    }
}

// MARK: Building blocks

struct Box<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 0) { content }
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 10).fill(Color(nsColor: .controlBackgroundColor)))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.primary.opacity(0.08)))
    }
}

private struct Bar: View {
    let fraction: Double
    let warn: Bool
    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(.quaternary)
                Capsule().fill(warn ? Color.orange : Color.green).frame(width: g.size.width * min(max(fraction, 0), 1))
            }
        }
        .frame(height: 6)
    }
}

private struct Pill: View {
    let title: String
    let selected: Bool
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(title).font(.callout.weight(selected ? .semibold : .regular))
                .padding(.horizontal, 12).padding(.vertical, 5)
                .background(Capsule().fill(selected ? Color.accentColor.opacity(0.18) : Color.primary.opacity(0.06)))
                .foregroundStyle(selected ? Color.accentColor : Color.primary)
        }
        .buttonStyle(.plain)
    }
}
