import SwiftUI

/// Both entry points share this preflight page; no fake defaults are saved.
struct BIAEntryView: View {
    let client: WearableProbeClient
    @EnvironmentObject private var store: BIAStore
    @State private var confirmed = false
    var body: some View {
        Group {
            if confirmed { BIAView(client: client) }
            else if store.isLoadingProfile { ProgressView("读取测量资料") }
            else { BIAProfileForm { confirmed = true }.id(store.scope) }
        }.navigationTitle(confirmed ? "生物阻抗与体成分" : "测量资料")
            .navigationBarTitleDisplayMode(.inline).toolbar(.visible, for: .navigationBar).toolbar(.hidden, for: .tabBar)
            .onChange(of: store.scope) { _, _ in confirmed = false }
    }
}

struct BIAProfileForm: View {
    var onSaved: () -> Void
    @EnvironmentObject private var store: BIAStore
    @EnvironmentObject private var health: HealthOverviewStore
    @AppStorage("biaReferenceSex") private var referenceSex = "auto"
    @AppStorage("healthReferenceAge") private var referenceAge = ""
    @State private var height = ""
    @State private var weight = ""
    @State private var age = ""
    @State private var sex = HealthReferenceSex.unspecified
    @State private var saving = false
    @State private var failure: String?
    @State private var initialized = false
    @FocusState private var field: Int?
    private var profile: BIAProfile? {
        guard let h = decimal(height), let w = decimal(weight), let a = Int(age) else { return nil }
        return BIAProfile(heightCM: h, weightKG: w, sex: sex, age: a)
    }
    private func decimal(_ text: String) -> Double? {
        Double(text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: "."))
    }
    var body: some View {
        Form {
            Section {
                Label("先确认这次的测量资料", systemImage: "person.crop.rectangle")
                    .font(.headline)
                input("身高", unit: "cm", text: $height, identifier: "biaProfileHeight", focus: 0)
                input("体重", unit: "kg", text: $weight, identifier: "biaProfileWeight", focus: 1)
                Picker("性别", selection: $sex) {
                    Text("请选择").tag(HealthReferenceSex.unspecified)
                    Text("女").tag(HealthReferenceSex.female)
                    Text("男").tag(HealthReferenceSex.male)
                }.accessibilityIdentifier("biaProfileSex")
                HStack {
                    Text("年龄")
                    TextField("填写年龄", text: $age).keyboardType(.numberPad).focused($field, equals: 2)
                        .multilineTextAlignment(.trailing).accessibilityIdentifier("biaProfileAge")
                    Text("岁").foregroundStyle(SleepPalette.muted)
                }
            } footer: {
                Text("资料保存在当前账号的本机空间，可再次修改。仅用于资料记录、BMI 对照与参考分组，不据此计算体脂率，也不会自动改写手环资料。")
            }.listRowBackground(SleepPalette.surface)
            Section {
                LabeledContent("BMI 对照", value: profile.map { $0.bmi.formatted(.number.precision(.fractionLength(1))) } ?? "—")
                    .accessibilityIdentifier("biaProfileBMIPreview")
                Text("根据身高体重估算，报告以设备值为准").font(.caption).foregroundStyle(SleepPalette.muted)
                if let profile, !profile.supportsAdultReference {
                    Text("未满18岁仅记录设备值，不套用本表成人分档。").font(.caption)
                }
            }.listRowBackground(SleepPalette.surface)
            Section {
                Button {
                    guard let profile, let scope = store.scope else { return }
                    field = nil; saving = true; failure = nil
                    Task {
                        let success = await store.saveProfile(profile, scope: scope)
                        saving = false
                        if success { onSaved() } else { failure = store.error ?? "账号已变更，请重新填写。" }
                    }
                } label: {
                    HStack { Text("保存并继续"); Spacer(); if saving { ProgressView() } else { Image(systemName: "arrow.right") } }
                        .frame(minHeight: 44)
                }.disabled(profile == nil || store.scope == nil || store.isLoadingProfile || saving)
                    .accessibilityIdentifier("biaProfileContinue")
                if let failure { Text(failure).font(.caption).foregroundStyle(CanopyTheme.color { $0.chart(0) }) }
            } footer: {
                Text("请填写真实资料：身高50～250 cm、体重10～400 kg、年龄1～120岁。缺失项不会用0代替。")
            }.listRowBackground(SleepPalette.surface)
        }.scrollContentBackground(.hidden).background { CanopyBackdrop() }.foregroundStyle(SleepPalette.ink)
            .scrollDismissesKeyboard(.interactively)
            .toolbar { ToolbarItemGroup(placement: .keyboard) { Spacer(); Button("完成") { field = nil } } }
            .task { prefill() }
    }
    private func input(_ title: String, unit: String, text: Binding<String>, identifier: String, focus: Int) -> some View {
        HStack {
            Text(title)
            TextField("填写" + title, text: text).keyboardType(.decimalPad).focused($field, equals: focus)
                .multilineTextAlignment(.trailing).accessibilityIdentifier(identifier)
            Text(unit).foregroundStyle(SleepPalette.muted)
        }
    }
    private func prefill() {
        guard !initialized else { return }; initialized = true
        if let profile = store.profile {
            height = String(profile.heightCM); weight = String(profile.weightKG)
            age = String(profile.age); sex = profile.sex
        } else {
            // Only genuinely read measurements can prefill empty fields.
            let observations = health.snapshot?.observations ?? []
            func latest(_ metric: HealthMetric) -> Double? {
                observations.filter { $0.metric == metric && metric.accepts($0.value) }.max { $0.end < $1.end }?.value
            }
            height = latest(.height).map { String($0) } ?? ""
            weight = latest(.weight).map { String($0) } ?? ""
            age = Int(referenceAge).map { String($0) } ?? health.snapshot?.age.map { String($0) } ?? ""
            sex = HealthReferenceSex(rawValue: referenceSex) ?? health.snapshot?.referenceSex ?? .unspecified
        }
    }
}
