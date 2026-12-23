import Switcher
import SwiftUI
import UniformTypeIdentifiers

struct WindowSwitcherPage: View {
    let model: SettingsModel
    @State private var isChoosingApp = false

    var body: some View {
        Form {
            Section {
                Toggle(isOn: binding(\.isEnabled)) {
                    Text("Show the window switcher")
                    Text("Takes the place of the macOS app switcher.")
                }
            }
            Group {
                Section {
                    Toggle(isOn: binding(\.staysOpenOnRelease)) {
                        Text("Keep the switcher open after releasing Command")
                        Text("Choose a window with Return. When this is off, releasing Command chooses the selected window.")
                    }
                }
                Section {
                    Picker("Size", selection: binding(\.size)) {
                        Text("Small").tag(SwitcherMetrics.Size.small)
                        Text("Medium").tag(SwitcherMetrics.Size.medium)
                        Text("Large").tag(SwitcherMetrics.Size.large)
                    }
                    .pickerStyle(.segmented)
                    Picker("Show on", selection: binding(\.showOn)) {
                        Text("Active screen").tag(SwitcherScreenResolver.ShowOn.activeScreen)
                        Text("Screen with the pointer").tag(SwitcherScreenResolver.ShowOn.screenWithPointer)
                        Text("Screen with the menu bar").tag(SwitcherScreenResolver.ShowOn.screenWithMenuBar)
                    }
                }
                Section {
                    Toggle(isOn: binding(\.showsDockPreviews)) {
                        Text("Show an app's windows when the pointer rests on its Dock icon")
                    }
                    Picker("Show windows from", selection: binding(\.dockPreviewsCurrentSpaceOnly)) {
                        Text("All Spaces").tag(false)
                        Text("The current Space").tag(true)
                    }
                    .disabled(!model.switcher.showsDockPreviews)
                } header: {
                    Text("Dock previews")
                }
                exceptions
            }
            .disabled(!model.switcher.isEnabled)
        }
        .formStyle(.grouped)
        .fileImporter(isPresented: $isChoosingApp, allowedContentTypes: [.application]) { result in
            guard let bundleID = (try? result.get()).flatMap({ Bundle(url: $0)?.bundleIdentifier }) else { return }
            set(AppExceptionRow.adding(bundleID, to: model.switcher.exceptions))
        }
    }

    private var exceptions: some View {
        Section {
            ForEach(AppExceptionRow.rows(for: model.switcher.exceptions)) { row in
                // Not a labelled row: that puts the menu on a line of its own when the name is long, and the rows
                // then differ in height.
                HStack {
                    Label {
                        Text(row.name)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    } icon: {
                        Image(nsImage: row.icon)
                            .resizable()
                            .frame(width: 20, height: 20)
                    }
                    Spacer()
                    Menu(row.summary) {
                        Toggle("Hide from the switcher", isOn: flag(row.id, \.isHiddenFromSwitcher))
                        Picker("Leave Command Tab to this app", selection: choice(row.id)) {
                            Text("Never").tag(AppException.ShortcutOff.never)
                            Text("In full screen").tag(AppException.ShortcutOff.inFullScreen)
                            Text("Always").tag(AppException.ShortcutOff.always)
                        }
                        Toggle("Leave out of Dock previews", isOn: flag(row.id, \.isLeftOutOfDockPreviews))
                        Divider()
                        Button("Remove") { set(AppExceptionRow.removing(row.id, from: model.switcher.exceptions)) }
                    }
                    .fixedSize()
                }
            }
            Button("Add App…") { isChoosingApp = true }
        } header: {
            Text("App exceptions")
        } footer: {
            ShortcutsButton(model: model)
        }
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

    private func choice(_ bundleID: String) -> Binding<AppException.ShortcutOff> {
        Binding { entry(bundleID).shortcutOff } set: { newValue in
            set(AppExceptionRow.changing(bundleID, in: model.switcher.exceptions) { $0.shortcutOff = newValue })
        }
    }
}
