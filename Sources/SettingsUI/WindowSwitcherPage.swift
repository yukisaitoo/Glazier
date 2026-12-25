import Switcher
import SwiftUI
import UniformTypeIdentifiers

struct WindowSwitcherPage: View {
    let model: SettingsModel
    @State private var isChoosingApp = false

    var body: some View {
        Form {
            Group {
                Section {
                    Toggle(isOn: binding(\.isEnabled)) {
                        Text("Show the window switcher")
                        Text(model.failure(of: .switcher)?.text ?? "Takes the place of the macOS app switcher.")
                    }
                }
                Group {
                    Section {
                        Toggle("Keep the switcher open after releasing Command", isOn: binding(\.staysOpenOnRelease))
                    }
                    Section {
                        sizePicker(\.size)
                        Picker("Show on", selection: binding(\.showOn)) {
                            Text("Active screen").tag(SwitcherScreenResolver.ShowOn.activeScreen)
                            Text("Screen with the pointer").tag(SwitcherScreenResolver.ShowOn.screenWithPointer)
                            Text("Screen with the menu bar").tag(SwitcherScreenResolver.ShowOn.screenWithMenuBar)
                        }
                    }
                }
                .disabled(!model.switcher.isEnabled)
                Section {
                    Toggle(isOn: binding(\.showsDockPreviews)) {
                        Text("Show an app’s windows on hover")
                        if let failure = model.startFailures[.dockPreviews] { Text(failure.text) }
                    }
                    Group {
                        sizePicker(\.dockPreviewSize)
                        Picker("Show windows from", selection: binding(\.dockPreviewsCurrentSpaceOnly)) {
                            Text("All Spaces").tag(false)
                            Text("The current Space").tag(true)
                        }
                    }
                    .disabled(!model.switcher.showsDockPreviews)
                } header: {
                    Text("Dock Previews")
                }
                exceptions
                Group {
                    ShortcutsSection(page: .windowSwitcher, model: model)
                    Section("While the Switcher Is Open") {
                        ForEach(SwitcherKeyPolicy.listedKeys, id: \.title) { FixedShortcutRow(title: $0.title, keys: $0.keys) }
                    }
                }
                .disabled(!model.switcher.isEnabled)
            }
            .disabled(!model.isSetUp)
        }
        .formStyle(.grouped)
        .fileImporter(isPresented: $isChoosingApp, allowedContentTypes: [.application]) { result in
            guard let bundleID = (try? result.get()).flatMap({ Bundle(url: $0)?.bundleIdentifier }) else { return }
            set(AppExceptionRow.adding(bundleID, to: model.switcher.exceptions))
        }
    }

    private var exceptions: some View {
        // The switcher and the Dock previews both follow the exceptions.
        let isUsed = model.switcher.isEnabled || model.switcher.showsDockPreviews
        return Section {
            ForEach(model.switcher.exceptions.map(AppExceptionRow.init)) { row in
                // Not a labelled row: that puts the menu on a line of its own when the name is long, and the rows
                // then differ in height.
                HStack {
                    // Not a Label either: it sits lower than the menu.
                    Image(nsImage: row.icon)
                        .resizable()
                        .frame(width: 20, height: 20)
                        .accessibilityHidden(true)
                    Text(row.name)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer()
                    Menu(row.summary) {
                        Toggle("Hide from the switcher", isOn: flag(row.id, \.isHiddenFromSwitcher))
                        Toggle("Send Command Tab to this app", isOn: flag(row.id, \.getsCommandTab))
                        Toggle("Leave out of Dock previews", isOn: flag(row.id, \.isLeftOutOfDockPreviews))
                        Divider()
                        Button("Remove") { set(AppExceptionRow.removing(row.id, from: model.switcher.exceptions)) }
                    }
                    .fixedSize()
                }
            }
            .disabled(!isUsed)
            HStack {
                Button("Add App…") { isChoosingApp = true }
                Spacer()
                Button("Restore Built-In Apps") { set(AppExceptionRow.restoringBuiltIn(in: model.switcher.exceptions)) }
                    .disabled(!AppExceptionRow.lacksBuiltIn(model.switcher.exceptions))
            }
            .disabled(!isUsed)
        } header: {
            Text("App Exceptions")
        }
    }

    private func sizePicker(_ field: WritableKeyPath<SwitcherSettings, SwitcherMetrics.Size>) -> some View {
        Picker("Size", selection: binding(field)) {
            Text("Small").tag(SwitcherMetrics.Size.small)
            Text("Medium").tag(SwitcherMetrics.Size.medium)
            Text("Large").tag(SwitcherMetrics.Size.large)
        }
        .pickerStyle(.segmented)
    }

    private func binding<Value>(_ field: WritableKeyPath<SwitcherSettings, Value>) -> Binding<Value> {
        Binding { model.switcher[keyPath: field] } set: { newValue in
            var changed = model.switcher
            changed[keyPath: field] = newValue
            model.setSwitcher(changed)
        }
    }

    private func set(_ exceptions: [AppException]) {
        var changed = model.switcher
        changed.exceptions = exceptions
        model.setSwitcher(changed)
    }

    private func entry(_ bundleID: String) -> AppException {
        model.switcher.exceptions.first { $0.bundleIdentifier == bundleID } ?? AppException(bundleIdentifier: bundleID)
    }

    private func flag(_ bundleID: String, _ field: WritableKeyPath<AppException, Bool>) -> Binding<Bool> {
        Binding { entry(bundleID)[keyPath: field] } set: { newValue in
            set(AppExceptionRow.changing(bundleID, in: model.switcher.exceptions) { $0[keyPath: field] = newValue })
        }
    }

}
