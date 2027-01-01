import SwiftUI

/// Add a jar (batchID nil; `draft` prefills it) or edit one.
struct JarFormScreen: View {
    let batchID: String?
    var draft: Batch? = nil
    init(batchID: String?, draft: Batch? = nil) { self.batchID = batchID; self.draft = draft }

    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var batch = Logic.newBatch()
    @State private var loaded = false
    @State private var missing = false
    @State private var vegPick = ""
    @State private var vegCustom = ""
    @State private var formPick = ""
    @State private var formCustom = ""
    @State private var pickingTemplate = false
    @State private var pickingVegetable = false
    @State private var pickingForm = false
    @State private var pickingSpice = false
    private var listOpen: Bool { pickingTemplate || pickingVegetable || pickingForm || pickingSpice }
    @State private var newSpice = ""
    @State private var templateName = ""
    @State private var askTemplate = false
    @State private var askDelete = false
    @State private var aiText = ""
    @State private var aiStatus = ""
    @State private var aiBusy = false
    /// 7.4: In brine or Dry-salted — decides whether Water or Vegetables (g) sits on top; dry jars are saved without water.
    @State private var method: SaltMethod = .brine
    @State private var guessedDry = false   // the form switched to Dry-salted itself (once)
    /// 7.4: New jar shows only the few fields on top; the rest folds under "More details". Edit opens it.
    @State private var showMore = false

    private var isEdit: Bool { batchID != nil }
    private var settings: AppSettings { store.data.settings }
    private var vegetable: String { Logic.resolved(vegPick, vegCustom) }

    var body: some View {
        Group {
            if missing {
                Text("This jar is no longer here.").foregroundStyle(Theme.muted).frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                form
            }
        }
        .background(Theme.bg)
        .navigationTitle(isEdit ? "Edit jar" : "New jar")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .cancelSave(area: .jars, canSave: !vegetable.isEmpty && !missing, onCancel: { if !listOpen { dismiss() } }, onSave: { if !listOpen { save() } })
        .onAppear(perform: load)
    }

    private var form: some View {
        Form {
            if !isEdit { startSection }
            Section { basics } header: { SectionHeading("Basics", .jars) }
            Section {
                Button { withAnimation { showMore.toggle() } } label: {
                    HStack {
                        Text("More details").foregroundStyle(Area.jars.color)
                        Spacer(minLength: 0)
                        Image(systemName: showMore ? "chevron.up" : "chevron.down").foregroundStyle(Area.jars.color)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("jar-more-details")
                if !showMore {
                    Text("Form, start date, temperature, spices, lid, weight, reminders, photos and notes.")
                        .font(.caption).foregroundStyle(Theme.muted)
                }
            }
            if showMore { moreSections }
        }
        .formStyle(.grouped)
        .onChange(of: batch.name) { _, _ in guessMethod() }
        .onChange(of: vegPick) { _, _ in guessMethod() }
        .tint(Area.jars.color)
        .alert("Name this template", isPresented: $askTemplate) {
            TextField("e.g. Classic 2.5% carrots", text: $templateName)
            Button("Cancel", role: .cancel) {}
            Button("Save") { saveTemplate() }
        }
        .confirmationDialog("Delete this jar?", isPresented: $askDelete, titleVisibility: .visible) {
            Button("Delete this jar", role: .destructive) { deleteJar() }
            Button("Keep it", role: .cancel) {}
        } message: { Text("You can undo it for a few seconds afterwards.") }
    }

    @ViewBuilder private var moreSections: some View {
            Section { details } header: { SectionHeading("Details", .jars) }
            Section { spices } header: { SectionHeading("Spices", .jars) }
            Section { equipment } header: { SectionHeading("Equipment", .jars) }
            Section { reminders } header: { SectionHeading("Reminders", .jars) }
            Section {
                PhotoStrip(names: $batch.photos, editable: true, area: .jars)
                NamedField(nil, text: $batch.notes, example: Text("Notes — anything worth remembering"), axis: .vertical).lineLimit(2...8)
                    .accessibilityIdentifier("jar-notes")
            } header: { SectionHeading("Photos and notes", .jars) }
            Section {
                Button("Save as a template") { templateName = batch.name.isEmpty ? vegetable : batch.name; askTemplate = true }
                    .buttonStyle(QuietButtonStyle(area: .jars)).accessibilityIdentifier("jar-save-template")
                Text("A template keeps these settings so you can start the next jar from them.").font(.caption).foregroundStyle(Theme.muted)
                if isEdit {
                    Button("Delete this jar") { askDelete = true }
                        .foregroundStyle(Theme.problem).accessibilityIdentifier("jar-delete")
                }
            }
    }

    // MARK: Sections

    @ViewBuilder private var startSection: some View {
        let presets = store.data.livePresets
        if !presets.isEmpty || AI.hasKey {
            Section {
                if !presets.isEmpty {
                    SearchPickButton(title: "Start from a template", items: AppPicks.templates(presets), chosen: [""],
                                     tint: Area.jars.color, key: "jar-template-pick", isOpen: $pickingTemplate) { applyPreset($0) }
                }
                if AI.hasKey {
                    NamedField(nil, text: $aiText, example: Text("Describe it and let AI fill this in"), axis: .vertical).lineLimit(2...5)
                        .accessibilityIdentifier("jar-ai-text")
                    Text("e.g. Carrot sticks in a 2.5% brine, about 20°C, glass weight, burping lid, garlic and dill, taste every 3 days.")
                        .font(.caption).foregroundStyle(Theme.muted)
                    Button(aiBusy ? "Building…" : "Build jar with AI") { buildWithAI() }
                        .buttonStyle(QuietButtonStyle(area: .jars)).disabled(aiBusy || aiText.trimmingCharacters(in: .whitespaces).isEmpty)
                        .accessibilityIdentifier("jar-ai-build")
                    if !aiStatus.isEmpty { Text(aiStatus).font(.caption).foregroundStyle(Theme.muted) }
                }
            } header: { SectionHeading("Start", .jars) }
        }
    }

    /// 7.4: the few fields on top — name, vegetable, then Vegetables (g) for a dry-salted jar or Water (ml) in brine,
    /// the salt calculator and the salt.
    @ViewBuilder private var basics: some View {
        NamedField(Text("Name"), text: $batch.name, example: Text("e.g. Spicy carrot #1"), phone: Text("Name, e.g. Spicy carrot #1")).accessibilityIdentifier("jar-name")
        JarChoicePicker(title: "Vegetable", options: vegOptions, pick: $vegPick, custom: $vegCustom, id: "jar-vegetable", isOpen: $pickingVegetable)
        if method == .dry {
            JarNumberField(title: "Vegetables (g)", value: $batch.vegGrams, id: "jar-veg-grams")
        } else {
            JarNumberField(title: "Water (ml)", value: $batch.waterMl, id: "jar-water")
        }
        SaltCalculator(batch: $batch, method: $method)
        JarNumberField(title: "Salt (g)", value: $batch.saltGrams, id: "jar-salt")
        if method == .brine, let v = Logic.computeBrinePercent(salt: batch.saltGrams, water: batch.waterMl) {
            let ok = Logic.isBrineInRange(v)
            HStack(spacing: 6) {
                Text("Brine").foregroundStyle(Theme.muted)
                Text(String(format: "%.1f%%", v)).fontWeight(.semibold)
                Text(ok ? "✓ in the 2–3% sweet spot" : "typical range is 2–3%").foregroundStyle(ok ? Theme.ok : Theme.muted)
                Spacer(minLength: 0)
            }
            .font(.subheadline).accessibilityIdentifier("jar-brine-line")
        }
    }

    /// 7.4: the rest of the jar's facts, under More details.
    @ViewBuilder private var details: some View {
        JarChoicePicker(title: "Form", options: formOptions, allowNone: true, pick: $formPick, custom: $formCustom, id: "jar-form", isOpen: $pickingForm)
        DatePicker("Start date", selection: Binding(
            get: { Logic.date(fromDay: batch.startDate) ?? Date() },
            set: { batch.startDate = Logic.isoDay($0) }), displayedComponents: .date)
            .accessibilityIdentifier("jar-start-date")
        LoggedByPicker(name: $batch.loggedBy)
        if method == .brine { JarNumberField(title: "Vegetables (g)", value: $batch.vegGrams, id: "jar-veg-grams") }
        JarNumberField(title: "Room temperature (°C)", value: $batch.roomTempC, id: "jar-room-temp")
        JarNumberField(title: "Jar size (ml)", value: $batch.jarSizeMl, id: "jar-size")
    }

    @ViewBuilder private var spices: some View {
        ChipPicker(options: spiceOptions, selection: $batch.additions, area: .jars, id: "jar-spice")
        if spiceOptions.count > AppPicks.many {
            SearchPickButton(items: AppPicks.words(spiceOptions), chosen: Set(batch.additions), several: true, label: "Find a spice",
                             tint: Area.jars.color, key: "jar-spice-find", isOpen: $pickingSpice,
                             add: { newSpice = $0; addSpice() }) { a in
                if batch.additions.contains(a) { batch.additions.removeAll { $0 == a } } else { batch.additions.append(a) }
            }
        }
        HStack {
            NamedField(nil, text: $newSpice, example: Text("Add your own spice")).onSubmit(addSpice).accessibilityIdentifier("jar-spice-new")
            Button("Add", action: addSpice).buttonStyle(QuietButtonStyle(area: .jars))
                .disabled(newSpice.trimmingCharacters(in: .whitespaces).isEmpty).accessibilityIdentifier("jar-spice-add")
        }
        // 7.3: how much of each chosen spice — it goes into the recipe made from this jar.
        ForEach(batch.additions, id: \.self) { a in
            HStack {
                Text(a)
                Spacer(minLength: Theme.gap)
                NamedField(nil, text: Binding(
                    get: { batch.additionAmounts[a] ?? "" },
                    set: { batch.additionAmounts[a] = $0.isEmpty ? nil : $0 }), example: Text("Amount, e.g. 40 g"))
                    .multilineTextAlignment(.trailing).frame(maxWidth: 180)
                    .accessibilityIdentifier("jar-spice-amount-\(a)")
            }
        }
    }

    @ViewBuilder private var equipment: some View {
        NamedField(Text("Vessel"), text: $batch.vesselType, example: Text("e.g. Glass jar, crock"), phone: Text("Vessel, e.g. Glass jar, crock")).accessibilityIdentifier("jar-vessel")
        Picker("Weight", selection: $batch.weightType) {
            ForEach(Logic.WEIGHT_TYPES + (Logic.WEIGHT_TYPES.contains(batch.weightType) ? [] : [batch.weightType]), id: \.self) { Text($0).tag($0) }
        }.accessibilityIdentifier("jar-weight")
        Picker("Lid", selection: $batch.lidType) {
            ForEach(Logic.LID_TYPES + (Logic.LID_TYPES.contains(batch.lidType) ? [] : [batch.lidType]), id: \.self) { Text($0).tag($0) }
        }.accessibilityIdentifier("jar-lid")
    }

    @ViewBuilder private var reminders: some View {
        Stepper(value: $batch.remindEveryDays, in: 0...60) {
            Text(batch.remindEveryDays == 0 ? "Taste-test reminder: off" : "Remind me to taste every \(batch.remindEveryDays) \(batch.remindEveryDays == 1 ? "day" : "days")")
        }
        .accessibilityIdentifier("jar-remind-days")
        Text("0 turns the taste-test reminder off for this jar.").font(.caption).foregroundStyle(Theme.muted)
        Toggle("Burp alarm", isOn: Binding(
            get: { batch.burpAlarm ?? (batch.lidType == "Plain lid") },
            set: { batch.burpAlarm = $0 }))
            .accessibilityIdentifier("jar-burp-alarm")
        Text(batch.burpAlarm != nil
             ? (batch.burpAlarm == true ? "On for this jar" : "Off for this jar")
             : (batch.lidType == "Plain lid" ? "On by itself for a plain lid" : "Off: this lid lets the gas out by itself"))
            .font(.caption).foregroundStyle(Theme.muted)
            .accessibilityIdentifier("jar-burp-caption")
    }

    // MARK: Lists

    private var vegOptions: [String] {
        var l = Logic.mergeVegetables(settings.customVegetables)
        if !vegPick.isEmpty, vegPick != JarChoicePicker.addOwn, !l.contains(vegPick) { l.append(vegPick) }
        return l
    }
    private var formOptions: [String] {
        var l = Logic.FORMS + settings.customForms.filter { !Logic.FORMS.contains($0) }
        if !formPick.isEmpty, formPick != JarChoicePicker.addOwn, !l.contains(formPick) { l.append(formPick) }
        return l
    }
    private var spiceOptions: [String] {
        var l = Logic.mergeSpices(settings.customSpices)
        for a in batch.additions where !l.contains(a) { l.append(a) }
        return l
    }

    // MARK: Actions

    private func load() {
        guard !loaded else { return }
        loaded = true
        if let id = batchID {
            guard let b = store.data.batch(id) else { missing = true; return }
            batch = b
        } else if let draft {
            batch = draft
        }
        if batchID == nil, batch.loggedBy.isEmpty { batch.loggedBy = store.data.settings.activePerson }
        vegPick = batch.vegetable; formPick = batch.form
        // 7.4: dry when the jar has no water, or (new jar) when its name or vegetable says kimchi, sauerkraut or cabbage.
        let looksDry = Logic.looksDrySalted(name: batch.name, vegetable: batch.vegetable)
        method = Logic.saltMethod(batch) == .dry || (!isEdit && looksDry) ? .dry : .brine
        guessedDry = !isEdit && looksDry
        showMore = isEdit || PictureArgs.has("jarFormMore")
    }

    /// 7.4: a new jar whose name or vegetable says kimchi, sauerkraut or cabbage turns Dry-salted by itself.
    private func guessMethod() {
        // Guess once: after that, In brine picked by hand stays In brine.
        guard loaded, !isEdit, !guessedDry, Logic.looksDrySalted(name: batch.name, vegetable: vegetable) else { return }
        method = .dry
        guessedDry = true
    }

    private func addSpice() {
        let n = newSpice.trimmingCharacters(in: .whitespaces)
        guard !n.isEmpty else { return }
        if let have = spiceOptions.first(where: { $0.lowercased() == n.lowercased() }) {
            if !batch.additions.contains(have) { batch.additions.append(have) }
        } else { batch.additions.append(n) }
        newSpice = ""
    }

    private func applyPreset(_ id: String) {
        guard let p = store.data.livePresets.first(where: { $0.id == id }) else { return }
        var b = Logic.batchFromPreset(p)
        b.id = batch.id; b.createdAt = batch.createdAt; b.photos = batch.photos; b.notes = batch.notes
        b.loggedBy = batch.loggedBy; b.name = batch.name; b.startDate = batch.startDate
        batch = b; vegPick = b.vegetable; formPick = b.form
    }

    private func buildWithAI() {
        aiBusy = true; aiStatus = "Building your jar…"
        Task {
            do {
                var built = try await AI.buildBatch(from: aiText)
                built.id = batch.id; built.createdAt = batch.createdAt
                batch = built; vegPick = built.vegetable; formPick = built.form
                aiStatus = "Filled in — look it over, then press Save."
            } catch { aiStatus = error.localizedDescription }
            aiBusy = false
        }
    }

    private func saveTemplate() {
        let n = templateName.trimmingCharacters(in: .whitespaces)
        guard !n.isEmpty else { return }
        var b = batch; b.vegetable = vegetable; b.form = Logic.resolved(formPick, formCustom)
        store.save(Logic.presetFromBatch(b, name: n))
        store.showToast("Template saved")
    }

    private func deleteJar() {
        let id = batch.id
        store.remove(batch: id)
        store.showToast("Jar removed", undo: { store.restore(batch: id) })
        Alarms.reschedule(store: store)
        dismiss()
    }

    private func save() {
        var b = batch
        if method == .dry { b.waterMl = nil }   // 7.4: a dry-salted jar has no water
        b.vegetable = vegetable
        b.form = Logic.resolved(formPick, formCustom)
        b.name = b.name.trimmingCharacters(in: .whitespacesAndNewlines)
        b.vesselType = b.vesselType.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !b.vegetable.isEmpty else { return }
        let s = settings
        let newVeg = !Logic.VEGETABLES.contains(b.vegetable) && !s.customVegetables.contains(b.vegetable)
        let newForm = !b.form.isEmpty && !Logic.FORMS.contains(b.form) && !s.customForms.contains(b.form)
        let newSpices = b.additions.filter { !Logic.COMMON_SPICES.contains($0) && !s.customSpices.contains($0) }
        if newVeg || newForm || !newSpices.isEmpty {
            store.updateSettings {
                if newVeg { $0.customVegetables.append(b.vegetable) }
                if newForm { $0.customForms.append(b.form) }
                $0.customSpices += newSpices
            }
        }
        store.save(b)
        Alarms.reschedule(store: store)
        dismiss()
        if !isEdit {
            let id = b.id
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                NotificationCenter.default.post(name: .openRoute, object: Route.jar(id))
            }
        }
    }
}
