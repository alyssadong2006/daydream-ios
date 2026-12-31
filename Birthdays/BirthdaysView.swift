import SwiftUI
import UniformTypeIdentifiers

private struct CalendarSyncAlert {
    let message: String
    let conflictID: UUID?

    init(_ message: String, conflictID: UUID? = nil) {
        self.message = message
        self.conflictID = conflictID
    }
}

struct BirthdaysView: View {
    @ObservedObject var store: BirthdayStore
    @ObservedObject var google: GoogleCalendarService
    @State private var editing: Birthday?
    @State private var showingNew = false
    @State private var syncAlert: CalendarSyncAlert?
    @State private var showingImporter = false
    @State private var showingGoogleSettings = false
    @State private var backupMessage: String?

    var body: some View {
        Group {
            Group {
                if store.birthdays.isEmpty {
                    VStack(spacing: 10) {
                        PixelArt.gift().frame(width: 96, height: 96)
                        Text("No birthdays yet").font(BdayTheme.font(22, .title3)).foregroundStyle(BdayTheme.ink)
                        Text("Tap + to add one.").font(BdayTheme.font(15, .subheadline)).foregroundStyle(BdayTheme.ink.opacity(0.8))
                    }
                    .multilineTextAlignment(.center)
                    .padding(24)
                    .bdayCard()
                    .padding(.horizontal, 24)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .accessibilityElement(children: .combine)
                } else {
                    let list = store.sortedByUpcoming()
                    List {
                        Button { showingGoogleSettings = true } label: {
                            HStack {
                                Label("Google Calendar", systemImage: "calendar")
                                    .font(BdayTheme.font(16, .body)).foregroundStyle(BdayTheme.ink)
                                Spacer()
                                Text(google.isConnected ? "Connected" : "Connect")
                                    .font(BdayTheme.font(13, .caption)).foregroundStyle(BdayTheme.ink.opacity(0.75))
                            }
                            .padding(.horizontal, 14).padding(.vertical, 10)
                            .bdayCard()
                        }
                        .buttonStyle(.plain)
                        .listRowInsets(EdgeInsets(top: 3, leading: 20, bottom: 3, trailing: 20))
                        .listRowBackground(Color.clear).listRowSeparator(.hidden)
                        if let err = store.lastError {
                            Text(err).foregroundStyle(Color(red: 0.70, green: 0.10, blue: 0.20)).font(.footnote)
                                .listRowInsets(EdgeInsets(top: 3, leading: 20, bottom: 3, trailing: 20))
                                .listRowBackground(Color.clear)
                        }
                        ForEach(list) { b in
                            Button { editing = b } label: { BirthdayRow(birthday: b) }
                                .buttonStyle(.plain)
                                .listRowInsets(EdgeInsets(top: 3, leading: 20, bottom: 3, trailing: 20))
                                .listRowBackground(Color.clear).listRowSeparator(.hidden)
                                .contextMenu {
                                    Button("Sync to Google Calendar", systemImage: "arrow.triangle.2.circlepath") { sync(b) }
                                    Button("Delete", systemImage: "trash", role: .destructive) { delete(b) }
                                }
                        }
                        .onDelete { offsets in
                            for offset in offsets { delete(list[offset]) }
                        }
                    }
                    .listStyle(.plain)
                    .listRowSpacing(0)
                    .scrollContentBackground(.hidden)
                }
            }
            .navigationTitle("Birthdays")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Menu {
                        if let file = exportFile() {
                            ShareLink(item: file, preview: SharePreview(file.filename)) {
                                Label("Export Backup", systemImage: "square.and.arrow.up")
                            }
                        }
                        Button { showingImporter = true } label: {
                            Label("Import Backup", systemImage: "square.and.arrow.down")
                        }
                    } label: { Image(systemName: "externaldrive") }
                    .accessibilityLabel("Backup")
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button { showingGoogleSettings = true } label: { Image(systemName: "calendar") }
                        .accessibilityLabel("Google Calendar settings")
                    Button { showingNew = true } label: { Image(systemName: "plus") }
                        .accessibilityLabel("Add birthday")
                }
            }
            .fileImporter(isPresented: $showingImporter, allowedContentTypes: [.json]) { result in
                importBackup(result)
            }
            .alert("Backup", isPresented: Binding(get: { backupMessage != nil }, set: { if !$0 { backupMessage = nil } })) {
                Button("OK", role: .cancel) { backupMessage = nil }
            } message: { Text(backupMessage ?? "") }
            .sheet(isPresented: $showingGoogleSettings) {
                NavigationStack {
                    GoogleSettingsView(google: google)
                        .toolbar {
                            ToolbarItem(placement: .topBarTrailing) {
                                Button("Done") { showingGoogleSettings = false }
                            }
                        }
                }
            }
            .sheet(isPresented: $showingNew) {
                BirthdayEditor(birthday: nil) { birthday in
                    store.add(birthday)
                    if google.isConnected { sync(birthday) }
                }
            }
            .sheet(item: $editing) { b in
                BirthdayEditor(birthday: b, onDelete: { delete(b) }) { birthday in
                    store.update(birthday)
                    if google.isConnected { sync(birthday) }
                }
            }
            .alert("Calendar sync needs attention", isPresented: Binding(get: { syncAlert != nil }, set: {
                if !$0 { syncAlert = nil }
            })) {
                if let id = syncAlert?.conflictID {
                    Button("Remove linked event anyway", role: .destructive) {
                        syncAlert = nil
                        deleteAfterConflict(id: id)
                    }
                    Button("Keep both", role: .cancel) { syncAlert = nil }
                } else {
                    Button("OK", role: .cancel) { syncAlert = nil }
                }
            } message: { Text(syncAlert?.message ?? "") }
        }
        .background { PixelWallpaper().ignoresSafeArea() }
        .tint(Color(red: 0.60, green: 0.34, blue: 0.64))
    }

    private func exportFile() -> BirthdayBackupFile? {
        guard let data = try? store.exportBackupData() else { return nil }
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        f.locale = Locale(identifier: "en_US_POSIX")
        return BirthdayBackupFile(data: data, filename: "Daydream-birthdays-\(f.string(from: Date())).json")
    }

    private func importBackup(_ result: Result<URL, Error>) {
        guard store.busyCalendarIDs.isEmpty else {
            backupMessage = "Wait for Google Calendar operations to finish before importing a birthday backup."
            return
        }
        switch result {
        case .failure(let error):
            backupMessage = "Import failed: \(error.localizedDescription)"
        case .success(let url):
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            do {
                let size = (try url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
                guard size <= BirthdayBackup.maxBytes else { throw BirthdayBackup.BackupError.tooLarge }
                let data = try Data(contentsOf: url)
                backupMessage = try store.importBackup(data).message
            } catch {
                backupMessage = "Import failed, nothing was changed. \(error.localizedDescription)"
            }
        }
    }

    private func sync(_ birthday: Birthday) {
        guard google.isConnected else {
            syncAlert = CalendarSyncAlert("Open Google Calendar from the Birthdays screen and connect your account first. Your birthday is saved locally.")
            return
        }
        guard store.beginCalendarWork(id: birthday.id) else {
            syncAlert = CalendarSyncAlert("This birthday already has a Google Calendar operation in progress. Wait for it to finish.")
            return
        }
        Task {
            defer { store.endCalendarWork(id: birthday.id) }
            do {
                let (eventID, calendarID) = try await google.upsert(birthday)
                guard var current = store.birthdays.first(where: { $0.id == birthday.id }) else { return }
                current.googleEventID = eventID
                current.googleCalendarID = calendarID
                store.update(current)
            } catch { syncAlert = CalendarSyncAlert("Saved locally, but Google Calendar sync may not have finished: \(error.localizedDescription). Check Calendar before deleting this birthday.") }
        }
    }

    private func delete(_ birthday: Birthday) {
        // A sheet can hold an older copy of the birthday while Google finishes linking it.
        guard let current = store.birthdays.first(where: { $0.id == birthday.id }) else { return }
        guard store.beginCalendarWork(id: current.id) else {
            syncAlert = CalendarSyncAlert("Wait for the Google Calendar operation to finish before deleting this birthday.")
            return
        }
        guard current.googleEventID != nil else {
            store.delete(id: current.id)
            store.endCalendarWork(id: current.id)
            return
        }
        guard google.isConnected else {
            store.endCalendarWork(id: current.id)
            syncAlert = CalendarSyncAlert("Connect to Google before deleting this birthday. It is still saved so its calendar event is not orphaned.")
            return
        }
        Task {
            defer { store.endCalendarWork(id: current.id) }
            do {
                try await google.deleteFuture(current)
                store.delete(id: current.id)
            } catch GoogleCalendarError.versionConflictForNewEvent {
                syncAlert = CalendarSyncAlert("Google rejected its event-version check (412). Daydream kept both copies. If you choose Remove linked event anyway, Daydream will recheck the event's ownership and that it has no past occurrences or guests, then remove the entire series without Google's version check. A simultaneous Calendar edit might be lost. Otherwise choose Keep both.", conflictID: current.id)
            } catch {
                syncAlert = CalendarSyncAlert("The birthday was kept because future Google Calendar events could not be safely removed: \(error.localizedDescription)")
            }
        }
    }

    private func deleteAfterConflict(id: UUID) {
        guard store.beginCalendarWork(id: id) else {
            syncAlert = CalendarSyncAlert("Wait for the Google Calendar operation to finish before deleting this birthday.")
            return
        }
        Task {
            defer { store.endCalendarWork(id: id) }
            guard let current = store.birthdays.first(where: { $0.id == id }) else { return }
            do {
                try await google.deleteNewEventAfterConflict(current)
                store.delete(id: id)
            } catch {
                syncAlert = CalendarSyncAlert("The birthday was kept because Google could not confirm the linked event was safely removed: \(error.localizedDescription)")
            }
        }
    }
}

private struct BirthdayRow: View {
    let birthday: Birthday

    var body: some View {
        let now = Date()
        let days = BirthdayMath.daysUntil(month: birthday.month, day: birthday.day, from: now)
        let age = BirthdayMath.turningAge(month: birthday.month, day: birthday.day, birthYear: birthday.birthYear, from: now)
        HStack(spacing: 12) {
            PixelArt.gift().frame(width: 34, height: 34)
            VStack(alignment: .leading, spacing: 2) {
                Text(birthday.nickname).font(BdayTheme.font(18, .headline)).foregroundStyle(BdayTheme.ink)
                Text("\(Calendar.current.monthSymbols[birthday.month - 1]) \(birthday.day)")
                    .font(BdayTheme.font(14, .subheadline)).foregroundStyle(BdayTheme.ink.opacity(0.75))
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                if let days { Text(BirthdayMath.countdownText(days: days)).font(BdayTheme.font(15, .subheadline))
                    .foregroundStyle(days == 0 ? Color(red: 0.80, green: 0.15, blue: 0.45) : BdayTheme.ink) }
                if let age { Text("Turning \(age)").font(BdayTheme.font(12, .caption)).foregroundStyle(BdayTheme.ink.opacity(0.75)) }
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 10)
        .bdayCard()
        .contentShape(Rectangle())
    }
}

struct BirthdayEditor: View {
    @Environment(\.dismiss) private var dismiss
    private let original: Birthday?
    private let onDelete: (() -> Void)?
    private let onSave: (Birthday) -> Void

    @State private var nickname: String
    @State private var month: Int
    @State private var day: Int
    @State private var hasYear: Bool
    @State private var year: Int

    init(birthday: Birthday?, onDelete: (() -> Void)? = nil, onSave: @escaping (Birthday) -> Void) {
        original = birthday
        self.onDelete = onDelete
        self.onSave = onSave
        let thisYear = Calendar.current.component(.year, from: Date())
        _nickname = State(initialValue: birthday?.nickname ?? "")
        _month = State(initialValue: birthday?.month ?? 1)
        _day = State(initialValue: birthday?.day ?? 1)
        _hasYear = State(initialValue: birthday?.birthYear != nil)
        _year = State(initialValue: birthday?.birthYear ?? thisYear - 20)
    }

    private var currentYear: Int { Calendar.current.component(.year, from: Date()) }
    private var trimmed: String { nickname.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var validDate: Bool {
        BirthdayMath.isValid(month: month, day: day, birthYear: hasYear ? year : nil, currentYear: currentYear)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section { TextField("Nickname", text: $nickname) } header: { BdayTheme.header("Nickname") }
                    .listRowBackground(BdayTheme.rowFill)
                Section {
                    Picker("Month", selection: $month) {
                        ForEach(1...12, id: \.self) { Text(Calendar.current.monthSymbols[$0 - 1]).tag($0) }
                    }
                    Picker("Day", selection: $day) {
                        ForEach(1...BirthdayMath.maxDay(month: month), id: \.self) { Text("\($0)").tag($0) }
                    }
                    Toggle("Include birth year", isOn: $hasYear)
                    if hasYear {
                        Picker("Year", selection: $year) {
                            ForEach((1900...currentYear).reversed(), id: \.self) { Text(String($0)).tag($0) }
                        }
                    }
                    if !validDate {
                        Text("Feb 29 requires a leap birth year.").font(.footnote).foregroundStyle(.red)
                    } else if month == 2 && day == 29 {
                        Text("In non-leap years this is celebrated on Feb 28.").font(.footnote).foregroundStyle(BdayTheme.ink.opacity(0.75))
                    }
                } header: { BdayTheme.header("Date") }
                .listRowBackground(BdayTheme.rowFill)
                if let onDelete {
                    Section {
                        Button("Delete", role: .destructive) { onDelete(); dismiss() }
                    }
                    .listRowBackground(BdayTheme.rowFill)
                }
            }
            .scrollContentBackground(.hidden)
            .background { PixelWallpaper().ignoresSafeArea() }
            .tint(Color(red: 0.60, green: 0.34, blue: 0.64))
            .navigationTitle(original == nil ? "New Birthday" : "Edit Birthday")
            .navigationBarTitleDisplayMode(.inline)
            .onChange(of: month) { _, m in day = min(day, BirthdayMath.maxDay(month: m)) }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        var b = original ?? Birthday(nickname: trimmed, month: month, day: day)
                        b.nickname = trimmed; b.month = month; b.day = day
                        b.birthYear = hasYear ? year : nil
                        onSave(b); dismiss()
                    }
                    .disabled(trimmed.isEmpty || !validDate)
                }
            }
        }
    }
}

private enum BdayTheme {
    static let ink = Color(red: 0.30, green: 0.22, blue: 0.40)
    static let fill = Color(red: 1, green: 0.93, blue: 0.95)
    static let rowFill = Color.white.opacity(0.75)
    static func font(_ size: CGFloat, _ style: Font.TextStyle) -> Font {
        .custom("PixelifySans-Regular", size: size, relativeTo: style)
    }
    static func header(_ t: String) -> some View {
        Text(t).font(font(15, .subheadline)).foregroundStyle(ink).textCase(nil)
    }
}

private extension View {
    func bdayCard() -> some View {
        self.background(BdayTheme.fill.opacity(0.88), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(.white.opacity(0.9), lineWidth: 2.5))
            .shadow(color: BdayTheme.ink.opacity(0.10), radius: 6, y: 3)
    }
}
