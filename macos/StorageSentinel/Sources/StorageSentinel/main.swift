import SwiftUI
import AppKit
import Foundation
import UniformTypeIdentifiers

@main
struct StorageSentinelApp: App {
    var body: some Scene {
        WindowGroup { DashboardView().frame(minWidth: 850, minHeight: 680) }
        .windowStyle(.titleBar)
    }
}

struct Finding: Identifiable {
    let id = UUID()
    let severity: Severity
    let title: String
    let detail: String
    let action: String
    let repair: RepairKind
    init(severity: Severity, title: String, detail: String, action: String, repair: RepairKind = .none) { self.severity = severity; self.title = title; self.detail = detail; self.action = action; self.repair = repair }
    enum RepairKind: Equatable { case none, diskUtility, trash, syncLocations, storageSettings }
    enum Severity { case error, warning, info
        var symbol: String { switch self { case .error: "exclamationmark.octagon.fill"; case .warning: "exclamationmark.triangle.fill"; case .info: "info.circle.fill" } }
        var label: String { switch self { case .error: "Error"; case .warning: "Warning"; case .info: "Info" } }
        var tint: Color { switch self { case .error: .red; case .warning: .orange; case .info: .blue } }
    }
}

struct FolderUsage: Identifiable {\n    let id: String\n    let bytes: Int64\n}\n\nstruct ScanReport {
    let date: Date
    let volumeName: String
    let fileSystem: String
    let total: Int64
    let free: Int64
    let importantFree: Int64?
    let purgeable: Int64?
    let trashCount: Int
    let trashBytes: Int64
    let trashReadable: Bool
    let topFolders: [FolderUsage]
    let findings: [Finding]
    let notes: [String]
}

enum Inspector {
    static func run() async -> ScanReport {
        await Task.detached(priority: .userInitiated) { collect() }.value
    }

    private static func command(_ executable: String, _ args: [String]) -> String? {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: executable)
        p.arguments = args
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = FileHandle.nullDevice
        do {
            try p.run()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            p.waitUntilExit()
            guard p.terminationStatus == 0 else { return nil }
            return String(data: data, encoding: .utf8)
        } catch { return nil }
    }

    private static func collect() -> ScanReport {
        let fm = FileManager.default
        let home = fm.homeDirectoryForCurrentUser
        let root = URL(fileURLWithPath: "/")
        let keys: Set<URLResourceKey> = [.volumeTotalCapacityKey, .volumeAvailableCapacityKey, .volumeAvailableCapacityForImportantUsageKey, .volumeAvailableCapacityForOpportunisticUsageKey, .volumeNameKey, .volumeIsLocalKey]
        let rv = try? root.resourceValues(forKeys: keys)
        let total = Int64(rv?.volumeTotalCapacity ?? 0)
        let free = Int64(rv?.volumeAvailableCapacity ?? 0)
        let important = rv?.volumeAvailableCapacityForImportantUsage.map(Int64.init)
        let opportunistic = rv?.volumeAvailableCapacityForOpportunisticUsage.map(Int64.init)
        let diskInfo = command("/usr/sbin/diskutil", ["info", "-plist", "/"]) ?? ""
        let apfsInfo = command("/usr/sbin/diskutil", ["apfs", "list", "-plist"]) ?? ""
        let fs = diskInfo.localizedCaseInsensitiveContains("apfs") || apfsInfo.localizedCaseInsensitiveContains("apfs") ? "APFS (diskutil confirmed)" : "Not confirmed (see diagnostic details)"
        var findings: [Finding] = []
        var notes: [String] = []
        if total == 0 { findings.append(.init(severity: .error, title: "Could not read disk capacity", detail: "macOS did not return volume capacity metadata. The scan may lack access or the volume may be unavailable.", action: "Check Disk Utility and macOS permissions. No changes were made.", repair: .diskUtility)) }
        if !diskInfo.isEmpty {
            notes.append("diskutil info completed successfully.")
            if diskInfo.localizedCaseInsensitiveContains("apfs") { notes.append("The startup volume reports APFS.") }
        } else {
            findings.append(.init(severity: .warning, title: "diskutil volume details unavailable", detail: "The read-only diskutil inspection did not return volume details.", action: "Open Disk Utility and inspect the startup volume manually.", repair: .diskUtility))
        }
        if !apfsInfo.isEmpty {
            notes.append("APFS container listing was readable.")
            if apfsInfo.localizedCaseInsensitiveContains("snapshot") {
                findings.append(.init(severity: .info, title: "APFS snapshots detected in container report", detail: "Snapshots can retain blocks after files are removed and affect apparent free space. This is not proof of a fault.", action: "Review snapshots in Disk Utility or Time Machine settings. Storage Sentinel will not delete snapshots."))
            }
        } else {
            findings.append(.init(severity: .warning, title: "APFS container report unavailable", detail: "Could not read the APFS container listing. APFS status and snapshot accounting may be incomplete.", action: "Run Disk Utility First Aid only after backing up important files.", repair: .diskUtility))
        }

        let trash = home.appendingPathComponent(".Trash", isDirectory: true)
        var trashCount = 0
        var trashBytes: Int64 = 0
        var trashReadable = false
        do {
            let urls = try fm.contentsOfDirectory(at: trash, includingPropertiesForKeys: [.fileSizeKey, .isDirectoryKey, .isUbiquitousItemKey], options: [])
            trashReadable = true
            trashCount = urls.count
            for u in urls {
                let values = try? u.resourceValues(forKeys: [.fileSizeKey, .isDirectoryKey])
                if values?.isDirectory == true {
                    let size = directorySize(u)
                    trashBytes += size
                } else { trashBytes += Int64(values?.fileSize ?? 0) }
            }
            if trashCount > 0 {
                findings.append(.init(severity: .info, title: "Items currently in your user Trash", detail: "\(trashCount) top-level item(s), approximately \(ByteCountFormatter.string(fromByteCount: trashBytes, countStyle: .file)).", action: "Review Trash in Finder yourself. This app never empties it."))
            }
        } catch {
            findings.append(.init(severity: .warning, title: "User Trash could not be inspected", detail: "Access to ~/.Trash failed or the folder is unavailable: \(error.localizedDescription)", action: "Inspect Trash in Finder. Do not change permissions recursively.", repair: .trash))
        }

        let syncPaths = [
            home.appendingPathComponent("Library/Mobile Documents"),
            home.appendingPathComponent("Library/CloudStorage"),
            home.appendingPathComponent("Library/Application Support/FileProvider")
        ]
        let existingSync = syncPaths.filter { fm.fileExists(atPath: $0.path) }.map { $0.lastPathComponent }
        if !existingSync.isEmpty {
            findings.append(.init(severity: .warning, title: "Cloud/File Provider locations present", detail: "Found: \(existingSync.joined(separator: ", ")). Sync services can restore files after local deletion or re-download cloud-managed items. Presence alone does not prove they caused the issue.", action: "Check iCloud Drive, OneDrive, Dropbox and other sync clients for the affected item's location and activity. Do not delete cloud copies to test.", repair: .syncLocations))
        } else {
            findings.append(.init(severity: .info, title: "No common cloud-sync folders detected", detail: "The common iCloud/File Provider paths were not found. Other sync software may still be installed.", action: "Check the affected file's parent folder and installed sync clients.", repair: .syncLocations))
        }

        let candidates = ["Desktop", "Documents", "Downloads", "Library", "Applications"]
        var folders: [FolderUsage] = []
        for name in candidates {
            let url = name == "Applications" ? URL(fileURLWithPath: "/Applications") : home.appendingPathComponent(name)
            if fm.fileExists(atPath: url.path) { folders.append(FolderUsage(id: name, bytes: directorySize(url))) }
        }
        if let important, important > free + 1_000_000_000 {
            findings.append(.init(severity: .info, title: "macOS reports additional important-use capacity", detail: "Ordinary available: \(ByteCountFormatter.string(fromByteCount: free, countStyle: .file)); important-use available: \(ByteCountFormatter.string(fromByteCount: important, countStyle: .file)). macOS exposes different capacity measures for different purposes.", action: "Compare these values with System Settings → General → Storage.", repair: .storageSettings))
        }
        if let opportunistic, opportunistic > free + 1_000_000_000 {
            findings.append(.init(severity: .info, title: "Purgeable/opportunistic space differs", detail: "Opportunistic available: \(ByteCountFormatter.string(fromByteCount: opportunistic, countStyle: .file)). macOS may reclaim some caches or snapshots when needed; this is not guaranteed immediately usable free space.", action: "Do not manually remove system caches or snapshots."))
        }
        findings.append(.init(severity: .info, title: "App-size totals are not the same as free space", detail: "Application bundles omit associated containers, support files, caches, user documents, snapshots, swap and shared APFS data. Summing app icons cannot reconcile volume capacity.", action: "Use the folder-size estimates below as clues, not a complete forensic accounting."))
        notes.append("All commands used were read-only: diskutil info and diskutil apfs list.")
        notes.append("Folder sizes are approximate allocated file sizes and may omit unreadable items, package internals, snapshots and shared APFS blocks.")
        return ScanReport(date: Date(), volumeName: rv?.volumeName ?? "Startup volume", fileSystem: fs, total: total, free: free, importantFree: important, purgeable: opportunistic, trashCount: trashCount, trashBytes: trashBytes, trashReadable: trashReadable, topFolders: folders, findings: findings, notes: notes)
    }

    private static func directorySize(_ url: URL) -> Int64 {
        guard let e = FileManager.default.enumerator(at: url, includingPropertiesForKeys: [.fileSizeKey, .isRegularFileKey], options: [.skipsHiddenFiles]) else { return 0 }
        var total: Int64 = 0
        for case let file as URL in e {
            if let v = try? file.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey]), v.isRegularFile == true {
                total += Int64(v.fileSize ?? 0)
            }
        }
        return total
    }
}

struct DashboardView: View {
    @State private var report: ScanReport?
    @State private var scanning = false
    @State private var showSafety = false

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            if scanning {
                Spacer()
                ProgressView("Inspecting APFS, disk capacity, Trash and sync indicators…").padding(40)
                Text("Read-only scan. No files are changed.").font(.caption).foregroundStyle(.secondary)
                Spacer()
            } else if let report {
                results(report)
            } else {
                Spacer()
                Image(systemName: "externaldrive.badge.magnifyingglass").font(.system(size: 58)).foregroundStyle(.blue)
                Text("Inspect your Mac first").font(.largeTitle.bold()).padding(.top, 12)
                Text("Check APFS, free-space accounting, Trash access and common sync causes before recommending anything.").multilineTextAlignment(.center).foregroundStyle(.secondary).frame(maxWidth: 540).padding(.top, 4)
                Button { Task { await scan() } } label: { Label("Start safe inspection", systemImage: "stethoscope") }.buttonStyle(.borderedProminent).controlSize(.large).padding(.top, 22)
                Spacer()
                Text("Read-only diagnostics • Apple Silicon • No cleanup or repair actions").font(.caption).foregroundStyle(.secondary).padding(.bottom, 18)
            }
        }
        .background(Color(nsColor: .windowBackgroundColor))
        .task { await scan() }
        .alert("Data protection guarantee", isPresented: $showSafety) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Scan is read-only. Repair buttons open the relevant macOS tool or folder so you can review and approve the fix. Disk Utility First Aid is a user-run filesystem repair and can modify the volume; back up important data first. This app never empties Trash, deletes snapshots, removes files, changes permissions, or runs privileged repair commands automatically.")
        }
    }

    private var header: some View {
        HStack(spacing: 12) {
            Image(systemName: "externaldrive.badge.checkmark").font(.system(size: 30)).foregroundStyle(.blue)
            VStack(alignment: .leading, spacing: 2) {
                Text("Storage Sentinel").font(.title.bold())
                Text("Mac health inspection • safe mode").font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Button("Safety") { showSafety = true }.buttonStyle(.bordered)
            Button { Task { await scan() } } label: { Label("Scan now", systemImage: "stethoscope") }.buttonStyle(.borderedProminent).disabled(scanning)
        }.padding(18)
    }

    private func results(_ r: ScanReport) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(r.volumeName).font(.title2.bold())
                        Text("\(r.fileSystem) • scanned \(r.date.formatted(date: .abbreviated, time: .shortened))").font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Label("Read-only", systemImage: "lock.shield").font(.caption.bold()).foregroundStyle(.green)
                }
                GroupBox("Storage capacity") {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(alignment: .firstTextBaseline) {
                            metric("Available", ByteCountFormatter.string(fromByteCount: r.free, countStyle: .file))
                            Spacer()
                            metric("Total", ByteCountFormatter.string(fromByteCount: r.total, countStyle: .file))
                        }
                        if r.total > 0 { ProgressView(value: Double(max(0, r.total-r.free))/Double(r.total)) }
                        HStack { Text("Used (total minus available)"); Spacer(); Text(ByteCountFormatter.string(fromByteCount: max(0,r.total-r.free), countStyle: .file)) }.font(.caption).foregroundStyle(.secondary)
                        if let v = r.importantFree { detailRow("Available for important use", v) }
                        if let v = r.purgeable { detailRow("Opportunistic / purgeable", v) }
                    }.padding(4)
                }
                GroupBox("Inspection findings (\(r.findings.count))") {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(r.findings) { f in
                            HStack(alignment: .top, spacing: 10) {
                                Image(systemName: f.severity.symbol).foregroundStyle(f.severity.tint).font(.title3)
                                VStack(alignment: .leading, spacing: 4) {
                                    HStack { Text(f.title).font(.headline); Spacer(); Text(f.severity.label.uppercased()).font(.system(size: 9, weight: .bold)).foregroundStyle(f.severity.tint) }
                                    Text(f.detail).font(.subheadline)
                                    Text("Suggested next step: \(f.action)").font(.caption).foregroundStyle(.secondary)
                                    if f.severity != .info && f.repair != .none {
                                        Button { performRepair(f) } label: { Label("Repair / Fix", systemImage: "wrench.and.screwdriver") }.buttonStyle(.bordered).controlSize(.small).padding(.top, 3)
                                    }
                                }
                            }.padding(.vertical, 10)
                            if f.id != r.findings.last?.id { Divider() }
                        }
                    }.padding(4)
                }
                GroupBox("Trash diagnostics") {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(r.trashReadable ? "\(r.trashCount) top-level item(s) in your user Trash" : "Could not read your user Trash")
                        Text("Approximate size: \(ByteCountFormatter.string(fromByteCount: r.trashBytes, countStyle: .file))").foregroundStyle(.secondary)
                        Text("Only ~/.Trash was inspected. External-volume Trash locations may differ.").font(.caption).foregroundStyle(.secondary)
                    }.padding(4)
                }
                GroupBox("Largest common folders (approximate)") {
                    ForEach(r.topFolders, id: \.0) { item in detailRow(item.0, item.1) }
                }
                GroupBox("Scan limitations") {
                    VStack(alignment: .leading, spacing: 5) { ForEach(r.notes, id: \.self) { Text("• \( $0 )").font(.caption).foregroundStyle(.secondary) } }.padding(4)
                }
                HStack {
                    Text("Scan made no changes. Repairs require your review in macOS.").font(.caption.bold()).foregroundStyle(.green)
                    Spacer()
                    Button("Export diagnostic report") { export(r) }.buttonStyle(.bordered)
                }
            }.padding(18)
        }
    }

    private func metric(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) { Text(value).font(.system(size: 26, weight: .semibold, design: .rounded)); Text(title).font(.caption).foregroundStyle(.secondary) }
    }
    private func detailRow(_ title: String, _ bytes: Int64) -> some View {
        HStack { Text(title); Spacer(); Text(ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)).monospacedDigit().foregroundStyle(.secondary) }.font(.subheadline)
    }
    private func performRepair(_ finding: Finding) {
        // Repairs are user-supervised. No filesystem repair is run automatically.
        switch finding.repair {
        case .diskUtility:
            NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Utilities/Disk Utility.app"))
        case .trash:
            NSWorkspace.shared.open(FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".Trash"))
        case .syncLocations:
            let home = FileManager.default.homeDirectoryForCurrentUser
            let cloud = home.appendingPathComponent("Library/CloudStorage")
            let mobile = home.appendingPathComponent("Library/Mobile Documents")
            NSWorkspace.shared.open(FileManager.default.fileExists(atPath: cloud.path) ? cloud : mobile)
        case .storageSettings:
            if let url = URL(string: "x-apple.systempreferences:com.apple.Storage-Settings.extension") { NSWorkspace.shared.open(url) }
        case .none:
            break
        }
    }

    private func scan() async {
        guard !scanning else { return }
        scanning = true
        let result = await Inspector.run()
        report = result
        scanning = false
    }
    private func export(_ r: ScanReport) {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "Storage-Sentinel-Report.txt"
        panel.allowedContentTypes = [.plainText]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        var lines = ["Storage Sentinel diagnostic report", "Date: \(r.date)", "Volume: \(r.volumeName)", "Filesystem: \(r.fileSystem)", "Total: \(r.total)", "Available: \(r.free)", "Trash readable: \(r.trashReadable)", "Trash items: \(r.trashCount)", "Trash bytes: \(r.trashBytes)", "", "FINDINGS"]
        for f in r.findings { lines += ["[\(f.severity.label)] \(f.title)", f.detail, "Next: \(f.action)", ""] }
        lines += ["NOTES"] + r.notes
        try? lines.joined(separator: "\n").write(to: url, atomically: true, encoding: .utf8)
    }
}
