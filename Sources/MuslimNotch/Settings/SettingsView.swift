import AppKit
import SwiftUI

struct SettingsView: View {
    let env: AppEnvironment

    var body: some View {
        TabView {
            GeneralSettings(env: env)
                .tabItem { Label("General", systemImage: "clock") }
            NotchSettings(env: env)
                .tabItem { Label("Notch", systemImage: "rectangle.topthird.inset.filled") }
            AzkarSettings(env: env)
                .tabItem { Label("Azkar", systemImage: "circle.hexagongrid") }
            QuranSettings(env: env)
                .tabItem { Label("Quran", systemImage: "book") }
            PrayerSettings(env: env)
                .tabItem { Label("Prayer", systemImage: "clock.badge.checkmark") }
            AboutSettings(env: env)
                .tabItem { Label("About", systemImage: "info.circle") }
        }
        .frame(width: 540, height: 540)
    }
}

// MARK: - General

private struct GeneralSettings: View {
    let env: AppEnvironment
    @State private var loginError: String?
    @State private var launchAtLogin = false

    private static let presets = [15, 30, 60, 120]

    var body: some View {
        @Bindable var s = env.settings
        Form {
            Section("Reminder") {
                Picker("Remind me every", selection: presetBinding) {
                    Text("15 minutes").tag(15)
                    Text("30 minutes").tag(30)
                    Text("1 hour").tag(60)
                    Text("2 hours").tag(120)
                    Text("Custom").tag(0)
                }
                if !Self.presets.contains(s.intervalMinutes) {
                    Stepper(value: $s.intervalMinutes, in: 1...720, step: 5) {
                        HStack {
                            Text("Custom interval")
                            Spacer()
                            TextField("", value: $s.intervalMinutes, format: .number)
                                .frame(width: 50).multilineTextAlignment(.trailing)
                            Text("min").foregroundStyle(.secondary)
                        }
                    }
                }
                Toggle("Align to the clock (e.g. on the hour)", isOn: $s.alignToClock)
                LabeledContent("Next reminder") {
                    Text(nextReminderText).foregroundStyle(.secondary)
                }
            }

            Section("Active hours") {
                Toggle("Only remind me between", isOn: $s.activeHoursEnabled)
                if s.activeHoursEnabled {
                    DatePicker("From", selection: minuteBinding($s.activeStartMinute), displayedComponents: .hourAndMinute)
                    DatePicker("To", selection: minuteBinding($s.activeEndMinute), displayedComponents: .hourAndMinute)
                }
                LabeledContent("Active days") { WeekdayPicker(selection: $s.activeWeekdays) }
                if s.activeWeekdays.isEmpty {
                    Text("Choose at least one day, or no reminders will be shown.")
                        .font(.caption).foregroundStyle(.orange)
                }
            }

            Section("Pause") {
                if s.isPaused, let until = s.pausedUntil {
                    LabeledContent("Paused until", value: until.formatted(date: .abbreviated, time: .shortened))
                    Button("Resume now") { env.resume() }
                } else {
                    HStack {
                        Button("Pause for 1 hour") { env.pause(for: 3600) }
                        Button("Pause until tomorrow") { env.pauseUntilTomorrow() }
                    }
                }
            }

            Section("Startup") {
                Toggle("Launch at login", isOn: Binding(
                    get: { launchAtLogin },
                    set: { on in
                        do {
                            try env.setLaunchAtLogin(on)
                            loginError = nil
                        } catch {
                            loginError = error.localizedDescription
                        }
                        launchAtLogin = env.launchAtLogin
                    }))
                if let loginError {
                    Text("\(loginError)\nTip: install the app in /Applications (./build.sh --install).")
                        .font(.caption).foregroundStyle(.red)
                }
            }
        }
        .formStyle(.grouped)
        .onAppear { launchAtLogin = env.launchAtLogin }
    }

    private var nextReminderText: String {
        guard let next = env.scheduler.nextFireDate else { return "None scheduled" }
        return next.formatted(date: Calendar.current.isDateInToday(next) ? .omitted : .abbreviated, time: .shortened)
    }

    private var presetBinding: Binding<Int> {
        Binding(
            get: { Self.presets.contains(env.settings.intervalMinutes) ? env.settings.intervalMinutes : 0 },
            set: { v in env.settings.intervalMinutes = v == 0 ? 45 : v })
    }

    /// DatePicker <-> minutes-since-midnight.
    private func minuteBinding(_ minutes: Binding<Int>) -> Binding<Date> {
        Binding(
            get: { Calendar.current.date(byAdding: .minute, value: minutes.wrappedValue, to: Calendar.current.startOfDay(for: Date()))! },
            set: { d in
                let c = Calendar.current.dateComponents([.hour, .minute], from: d)
                minutes.wrappedValue = (c.hour ?? 0) * 60 + (c.minute ?? 0)
            })
    }
}

private struct WeekdayPicker: View {
    @Binding var selection: Set<Int>

    var body: some View {
        let cal = Calendar.current
        let symbols = cal.veryShortWeekdaySymbols
        HStack(spacing: 4) {
            ForEach(0..<7, id: \.self) { offset in
                let day = (cal.firstWeekday - 1 + offset) % 7 + 1
                let on = selection.contains(day)
                Button {
                    if on { selection.remove(day) } else { selection.insert(day) }
                } label: {
                    Text(symbols[day - 1])
                        .font(.caption.weight(.semibold))
                        .frame(width: 24, height: 24)
                        .background(Circle().fill(on ? Color.accentColor : Color.secondary.opacity(0.15)))
                        .foregroundStyle(on ? Color.white : Color.primary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(cal.weekdaySymbols[day - 1])
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }
}

// MARK: - Notch

private struct NotchSettings: View {
    let env: AppEnvironment
    @State private var screens: [(id: UInt32, name: String)] = []
    @State private var focusStatus = SystemConditions.focusAuthorizationDescription

    var body: some View {
        @Bindable var s = env.settings
        Form {
            Section("Display") {
                Picker("Show on", selection: displayBinding) {
                    Text("Automatic (notch display, else main)").tag("auto")
                    Text("Main display").tag("main")
                    ForEach(screens, id: \.id) { screen in
                        Text(screen.name).tag("id:\(screen.id)")
                    }
                }
                Button("Show reminder now") { env.fireReminder(manual: true) }
            }

            Section("Behaviour") {
                LabeledContent("Hover to open after") {
                    HStack {
                        Slider(value: $s.hoverDelay, in: 1...5, step: 0.5).frame(width: 180)
                        Text("\(s.hoverDelay, specifier: "%.1f") s").monospacedDigit().frame(width: 44, alignment: .trailing)
                    }
                }
                Picker("Hide reminder after", selection: $s.autoDismissSeconds) {
                    Text("15 seconds").tag(15.0)
                    Text("30 seconds").tag(30.0)
                    Text("1 minute").tag(60.0)
                    Text("2 minutes").tag(120.0)
                    Text("5 minutes").tag(300.0)
                }
                Picker("Panel opens on", selection: $s.defaultTab) {
                    ForEach(DefaultTab.allCases) { Text($0.title).tag($0) }
                }
                Toggle(isOn: $s.arrowKeysWhileHovering) {
                    Text("Arrow keys navigate while the panel is open")
                    Text("The panel takes keyboard input while it is open, then hands it back. Off by default.")
                }
            }

            Section("Sound") {
                Toggle("Play a soft sound with each reminder", isOn: $s.soundEnabled)
                if s.soundEnabled {
                    HStack {
                        Picker("Sound", selection: $s.soundName) {
                            ForEach(SoundPlayer.choices, id: \.self) { Text($0).tag($0) }
                        }
                        Button("Preview") { SoundPlayer.play(s.soundName) }
                    }
                }
            }

            Section("Stay quiet") {
                Toggle("Don't show while a full-screen app or presentation is active", isOn: $s.skipWhenFullScreen)
                Toggle(isOn: $s.respectFocus) {
                    Text("Respect Focus / Do Not Disturb")
                    Text("Best effort: needs the Focus status permission. \(focusStatus).")
                }
                .onChange(of: s.respectFocus) { _, on in
                    if on { SystemConditions.requestFocusAuthorizationIfNeeded() }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
                        focusStatus = SystemConditions.focusAuthorizationDescription
                    }
                }
            }
        }
        .formStyle(.grouped)
        .onAppear(perform: loadScreens)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)) { _ in
            loadScreens()
        }
    }

    private var displayBinding: Binding<String> {
        Binding(get: { env.settings.display.storageValue },
                set: { env.settings.display = DisplayChoice(storageValue: $0) })
    }

    private func loadScreens() {
        screens = NSScreen.screens.compactMap { screen in
            screen.displayID.map { ($0, screen.localizedName + (screen.hasNotch ? " (notch)" : "")) }
        }
    }
}

// MARK: - Azkar

private struct AzkarSettings: View {
    let env: AppEnvironment
    @State private var selection: UUID?

    var body: some View {
        @Bindable var s = env.settings
        let store = env.azkar
        Form {
            Section("Tasbeeh") {
                Toggle("Count by clicking anywhere on the panel", isOn: $s.tasbeehEnabled)
                Text("Counts reset every day.").font(.caption).foregroundStyle(.secondary)
            }

            Section("When a reminder opens") {
                Picker("Show", selection: $s.azkarOpenMode) {
                    Text("The next dhikr each time").tag(AzkarOpenMode.cycle)
                    Text("Always the same dhikr").tag(AzkarOpenMode.fixed)
                }
                if s.azkarOpenMode == .fixed {
                    Picker("Dhikr", selection: $s.fixedDhikrID) {
                        Text("First in list").tag(UUID?.none)
                        ForEach(store.azkar) { Text($0.text.isEmpty ? "(empty)" : $0.text).tag(Optional($0.id)) }
                    }
                }
            }

            Section {
                List(selection: $selection) {
                    ForEach(store.azkar) { dhikr in
                        HStack {
                            Text(dhikr.target.map { "×\($0)" } ?? "")
                                .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                                .frame(width: 40, alignment: .leading)
                            Spacer()
                            Text(dhikr.text.isEmpty ? "(empty)" : dhikr.text)
                                .font(FontRegistry.azkar(size: 16))
                                .lineLimit(1)
                        }
                        .tag(dhikr.id)
                    }
                    .onMove { store.move(from: $0, to: $1) }
                    .onDelete { offsets in store.delete(ids: Set(offsets.map { store.azkar[$0].id })) }
                }
                .frame(minHeight: 130)

                HStack(spacing: 6) {
                    Button { selection = store.add("ذكر جديد").id } label: { Image(systemName: "plus") }
                        .accessibilityLabel("Add dhikr")
                    Button {
                        if let selection { store.delete(ids: [selection]) }
                        selection = nil
                    } label: { Image(systemName: "minus") }
                        .disabled(selection == nil)
                        .accessibilityLabel("Delete selected dhikr")
                    Spacer()
                    Text("Drag to reorder").font(.caption).foregroundStyle(.secondary)
                    Button("Restore defaults") { store.restoreDefaults(); selection = nil }
                }

                if let selection, let dhikr = store.azkar.first(where: { $0.id == selection }) {
                    DhikrEditor(dhikr: dhikr) { store.update($0) }
                        .id(dhikr.id)
                }
            } header: {
                Text("Azkar")
            }
        }
        .formStyle(.grouped)
    }
}

private struct DhikrEditor: View {
    @State var dhikr: Dhikr
    let onChange: (Dhikr) -> Void

    private var targetChoice: Binding<Int> {
        Binding(get: { dhikr.target ?? 0 }, set: { dhikr.target = $0 == 0 ? nil : $0; onChange(dhikr) })
    }

    var body: some View {
        TextField("Dhikr text", text: $dhikr.text, axis: .vertical)
            .font(FontRegistry.azkar(size: 20))
            .multilineTextAlignment(.trailing)
            .environment(\.layoutDirection, .rightToLeft)
            .lineLimit(1...3)
            .onChange(of: dhikr.text) { onChange(dhikr) }
        Picker("Target", selection: targetChoice) {
            Text("None").tag(0)
            Text("33").tag(33)
            Text("99").tag(99)
            Text("100").tag(100)
            if let t = dhikr.target, ![33, 99, 100].contains(t) { Text("\(t)").tag(t) }
        }
        Stepper("Custom target: \(dhikr.target.map(String.init) ?? "none")",
                value: Binding(get: { dhikr.target ?? 0 },
                               set: { dhikr.target = $0 <= 0 ? nil : $0; onChange(dhikr) }),
                in: 0...10_000)
    }
}

// MARK: - Quran

private struct QuranSettings: View {
    let env: AppEnvironment

    var body: some View {
        @Bindable var s = env.settings
        let quran = env.quran
        Form {
            Section("Reading") {
                LabeledContent("Font size") {
                    HStack {
                        Slider(value: $s.quranFontSize, in: 18...40, step: 1).frame(width: 200)
                        Text("\(Int(s.quranFontSize)) pt").monospacedDigit().frame(width: 44, alignment: .trailing)
                    }
                }
                Toggle("Show ayah numbers", isOn: $s.showAyahNumbers)
                Text("ٱلْحَمْدُ لِلَّهِ رَبِّ ٱلْعَـٰلَمِينَ" + (s.showAyahNumbers ? " " + ArabicNumerals.ayahMarker(2) : ""))
                    .font(FontRegistry.quran(size: s.quranFontSize))
                    .frame(maxWidth: .infinity)
                    .environment(\.layoutDirection, .rightToLeft)
                    .padding(.vertical, 6)
            }

            Section("Position") {
                if let surah = quran.currentSurah {
                    LabeledContent("Continue from", value: "\(surah.transliteration) (\(surah.number)), ayah \(quran.ayahNumber)")
                }
                Button("Start again from Al-Fatiha") { quran.go(surah: 1, ayah: 1) }
            }

            Section("Source") {
                Text("Quran text: Tanzil Quran Text (Uthmani, v1.1), © Tanzil Project, CC BY 3.0. Used verbatim.")
                Link("tanzil.net", destination: URL(string: "https://tanzil.net")!)
                Text("Font: Amiri Quran © The Amiri Project Authors, SIL Open Font License 1.1.")
            }
            .font(.callout)
        }
        .formStyle(.grouped)
        .onAppear { quran.loadIfNeeded() }
    }
}

// MARK: - Prayer

private struct PrayerSettings: View {
    let env: AppEnvironment
    @State private var latText = ""
    @State private var lonText = ""

    var body: some View {
        @Bindable var s = env.settings
        let store = env.prayer
        Form {
            Section("Location") {
                LabeledContent("Current") {
                    Text(s.prayerLatitude == nil ? "Not set" : s.prayerLocationName)
                        .foregroundStyle(.secondary)
                }
                HStack {
                    Button {
                        store.detectLocation()
                    } label: { Label("Detect My Location", systemImage: "location.fill") }
                    if store.locationState == .locating { ProgressView().controlSize(.small) }
                }
                if case .failed(let message) = store.locationState {
                    Text(message).font(.caption).foregroundStyle(.orange)
                }
                Picker("Or choose a city", selection: cityBinding) {
                    Text("—").tag("")
                    ForEach(CityPreset.all) { city in
                        Text("\(city.english) — \(city.arabic)").tag(city.id)
                    }
                }
                HStack {
                    Text("Coordinates")
                    Spacer()
                    TextField("Latitude", text: $latText).frame(width: 90)
                    TextField("Longitude", text: $lonText).frame(width: 90)
                    Button("Set") { applyCoordinates() }
                        .disabled(Double(latText) == nil || Double(lonText) == nil)
                }
                Text("Times use this Mac's time zone. Choosing a city also selects the calculation method used there.")
                    .font(.caption).foregroundStyle(.secondary)
            }

            Section("Calculation") {
                Picker("Method", selection: $s.calculationMethod) {
                    ForEach(CalculationMethod.allCases) { Text($0.title).tag($0) }
                }
                Picker("Asr", selection: $s.asrMethod) {
                    ForEach(AsrMethod.allCases) { Text($0.title).tag($0) }
                }
                Picker("High latitudes", selection: $s.highLatitudeRule) {
                    ForEach(HighLatitudeRule.allCases) { Text($0.title).tag($0) }
                }
                DisclosureGroup("Adjust minutes") {
                    ForEach(Prayer.allCases) { p in
                        Stepper(value: adjustmentBinding(p), in: -30...30) {
                            HStack {
                                Text(p.englishName)
                                Spacer()
                                Text(adjustmentLabel(s.prayerAdjustments[p.rawValue]))
                                    .monospacedDigit().foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }

            Section("Notch alerts") {
                Toggle("Remind me before the adhan", isOn: $s.preAdhanAlertEnabled)
                if s.preAdhanAlertEnabled {
                    Stepper(value: $s.preAdhanMinutes, in: 1...60) {
                        HStack {
                            Text("Minutes before")
                            Spacer()
                            Text("\(s.preAdhanMinutes) min").monospacedDigit().foregroundStyle(.secondary)
                        }
                    }
                }
                Toggle("Show the prayer at adhan time", isOn: $s.adhanAlertEnabled)
                Toggle("Play a soft sound with prayer alerts", isOn: $s.prayerSoundEnabled)
                Toggle("24-hour times", isOn: $s.prayerUse24Hour)
                Toggle(isOn: $s.prayerMinimalColors) {
                    Text("Minimal colors")
                    Text("Icons are white; only the current prayer shows its colour.")
                }
                HStack {
                    Button("Preview alert") { env.previewPrayerAlert() }
                    Button("Show prayer times") { env.showPrayerTimes() }
                }
                .disabled(!store.hasLocation)
            }

            if store.hasLocation {
                Section("Today") {
                    ForEach(store.day(Date())) { t in
                        LabeledContent {
                            Text(t.date.formatted(date: .omitted, time: .shortened)).monospacedDigit()
                        } label: {
                            Label {
                                Text("\(t.prayer.englishName) · \(t.arabicName)")
                            } icon: {
                                Image(systemName: t.prayer.symbol)
                                    .symbolRenderingMode(.hierarchical)
                                    .foregroundStyle(t.prayer.color)
                            }
                        }
                    }
                }
            }
        }
        .formStyle(.grouped)
        .onAppear {
            latText = env.settings.prayerLatitude.map { String(format: "%.4f", $0) } ?? ""
            lonText = env.settings.prayerLongitude.map { String(format: "%.4f", $0) } ?? ""
        }
        .onChange(of: env.settings.prayerLatitude) {
            latText = env.settings.prayerLatitude.map { String(format: "%.4f", $0) } ?? ""
            lonText = env.settings.prayerLongitude.map { String(format: "%.4f", $0) } ?? ""
        }
    }

    private var cityBinding: Binding<String> {
        Binding(
            get: {
                CityPreset.all.first {
                    abs($0.latitude - (env.settings.prayerLatitude ?? 999)) < 0.001 &&
                    abs($0.longitude - (env.settings.prayerLongitude ?? 999)) < 0.001
                }?.id ?? ""
            },
            set: { id in
                guard let city = CityPreset.all.first(where: { $0.id == id }) else { return }
                env.prayer.setLocation(latitude: city.latitude, longitude: city.longitude, name: city.arabic)
                env.settings.calculationMethod = city.method
            })
    }

    private func applyCoordinates() {
        guard let lat = Double(latText), let lon = Double(lonText),
              (-90...90).contains(lat), (-180...180).contains(lon) else { return }
        env.prayer.setLocation(latitude: lat, longitude: lon, name: String(format: "%.3f, %.3f", lat, lon))
    }

    private func adjustmentBinding(_ p: Prayer) -> Binding<Int> {
        Binding(get: { env.settings.prayerAdjustments[p.rawValue] },
                set: { env.settings.prayerAdjustments[p.rawValue] = $0 })
    }

    private func adjustmentLabel(_ v: Int) -> String {
        v == 0 ? "0 min" : (v > 0 ? "+\(v) min" : "\(v) min")
    }
}

// MARK: - About

private struct AboutSettings: View {
    let env: AppEnvironment

    var body: some View {
        Form {
            Section {
                VStack(spacing: 6) {
                    Image(systemName: "moon.stars.fill").font(.system(size: 36)).foregroundStyle(.yellow)
                    Text("Muslim Notch").font(.title2.bold())
                    Text("A quiet reminder in your notch to remember Allah.").foregroundStyle(.secondary)
                    Text("أَلَا بِذِكْرِ ٱللَّهِ تَطْمَئِنُّ ٱلْقُلُوبُ").font(FontRegistry.quran(size: 22)).padding(.top, 4)
                }
                .frame(maxWidth: .infinity)
            }
            Section("Licenses") {
                ScrollView {
                    Text(licenseText)
                        .font(.system(size: 11, design: .monospaced))
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(height: 220)
            }
        }
        .formStyle(.grouped)
    }

    private var licenseText: String {
        let dir = Bundle.main.resourceURL?.appendingPathComponent("Licenses")
        let files = ["Tanzil-Quran-Text-NOTICE.txt", "AmiriQuran-OFL.txt", "Amiri-OFL.txt"]
        let texts = files.compactMap { name in
            dir.flatMap { try? String(contentsOf: $0.appendingPathComponent(name), encoding: .utf8) }
                .map { "── \(name) ──\n\($0)" }
        }
        return texts.isEmpty ? "License files are bundled in the .app (Contents/Resources/Licenses)." : texts.joined(separator: "\n\n")
    }
}
