import SwiftUI
import UniformTypeIdentifiers

/// Turning the backup on, and getting everything back from one.
struct BackupView: View {
    private enum Want { case folder, file }
    @State private var backup = Backup.shared
    @State private var first = ""
    @State private var second = ""
    @State private var want = Want.folder
    @State private var choosing = false
    @State private var found: URL?          // a backup that is already in the folder
    @State private var inside: URL?
    @State private var asking = false
    @State private var opening: URL?
    @State private var prompt = false
    @State private var typed = ""
    @State private var ready: Date?
    @State private var wrong: String?
    private var style: Style { .shared }
    private var fits: Bool { first.count >= 8 && first == second }

    var body: some View {
        Form {
            if backup.on { running } else { starting }
            Section { Button("Restore from a backup", systemImage: "arrow.counterclockwise") { want = .file; choosing = true }.disabled(backup.busy) } footer: { Text("Replaces what is in Wisp now with what is in the backup.") }
        }
        .navigationTitle("Backup").navigationBarTitleDisplayMode(.inline)
        .fileImporter(isPresented: $choosing, allowedContentTypes: want == .folder ? [.folder] : [.item]) { r in
            guard case .success(let u) = r else { return }
            if want == .file { inside = nil; opening = u; typed = ""; prompt = true } else { Task { await chosen(u) } }
        }
        .confirmationDialog("This folder already has a Wisp backup", isPresented: $asking, titleVisibility: .visible) {
            Button("Restore it") { opening = found; typed = ""; after { prompt = true } }
            Button("Replace it", role: .destructive) { if let inside { Task { await turnOn(inside) } } }
        } message: { Text("Restore it to get your things back, or replace it with what is in Wisp now.") }
        .alert("Backup password", isPresented: $prompt) {
            SecureField("Password", text: $typed); Button("Cancel", role: .cancel) {}; Button("Restore") { Task { await restore() } }
        } message: { Text("This replaces what is in Wisp now.") }
        .alert("That didn't work", isPresented: Binding(get: { wrong != nil }, set: { if !$0 { wrong = nil } })) { Button("OK") {} } message: { Text(wrong ?? "") }
        .alert("Your backup is ready", isPresented: Binding(get: { ready != nil }, set: { _ in })) { Button("Close Wisp") { UserDefaults.standard.synchronize(); exit(0) } } message: { Text("It's from \((ready ?? .now).formatted(date: .abbreviated, time: .shortened)). Wisp will close. Open it again and everything will be there.") }
    }
    @ViewBuilder private var running: some View {
        Section {
            LabeledContent("Folder", value: backup.place ?? "")
            LabeledContent("Last backup", value: when)
            Button { saveNow() } label: { HStack { Text("Back up now"); Spacer(); if backup.busy { ProgressView() } } }.disabled(backup.busy)
        } header: { Text("Backup is on") } footer: {
            if let t = backup.trouble { Text(t).foregroundStyle(.red) } else { Text("Wisp saves by itself when you leave the app and something has changed. One older copy is kept for a few days.") }
        }
        Section { Button("Turn off backup", role: .destructive) { withAnimation { backup.stop() } } } footer: { Text("The file already in your folder stays there until you delete it.") }
    }
    @ViewBuilder private var starting: some View {
        Section {
            Text("Keeps your history, chats, bookmarks, open tabs, photo themes and settings in a file in your own iCloud Drive. If Wisp is ever deleted, you can get it all back.")
        } footer: { Text("No account and no server. Private tabs and website logins are never included.") }
        Section {
            SecureField("Password", text: $first).textContentType(.newPassword).accessibilityIdentifier("backup-first")
            SecureField("Same password again", text: $second).textContentType(.newPassword).accessibilityIdentifier("backup-second")
            Button { want = .folder; choosing = true } label: { HStack { Text("Choose a folder and turn on"); Spacer(); if backup.busy { ProgressView() } } }.disabled(!fits || backup.busy)
        } header: { Text("Turn on backup") } footer: { Text(hint) }
    }
    private var when: String { backup.last?.formatted(.relative(presentation: .named)) ?? "Not yet" }
    private var hint: String {
        if let t = backup.trouble { return t }
        if first.isEmpty { return "Choose a password with at least 8 characters, then a folder in iCloud Drive. The file is locked with it before it leaves this phone. If you forget the password, nobody can open the backup, so save it somewhere safe." }
        if first.count < 8 { return "Use at least 8 characters." }
        if second.isEmpty { return "Type it once more." }
        return first != second ? "Those two don't match yet." : "Next, pick a folder in iCloud Drive."
    }
    private func saveNow() { Task { await backup.save(); if backup.trouble == nil { Haptics.shared.double(); Sounds.shared.keep() } } }
    private func after(_ f: @escaping () -> Void) { Task { try? await Task.sleep(for: .seconds(0.45)); f() } }
    private func chosen(_ u: URL) async {
        if let f = await Backup.found(in: u) { found = f; inside = u; after { asking = true } } else { await turnOn(u) }
    }
    private func turnOn(_ u: URL) async { if await backup.start(first, in: u) { first = ""; second = ""; Haptics.shared.double(); Sounds.shared.keep() } }
    private func restore() async {
        guard let opening else { return }
        do { ready = try await backup.bring(opening, inside: inside, typed) }
        catch { let e = error; after { wrong = (e as? Vault.Trouble)?.errorDescription ?? "Wisp couldn't open that file. If it's in iCloud Drive, make sure it has finished downloading." } }
        typed = ""
    }
}
