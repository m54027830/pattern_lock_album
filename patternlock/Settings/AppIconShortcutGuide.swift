import SwiftUI

struct ShortcutGuideStep: Decodable, Identifiable {
    struct Ring: Decodable {
        let x, y, width, height: CGFloat
    }

    let id: String
    let width, height: CGFloat
    let rings: [Ring]

    // Both the in-app guide and the self-contained web manual read this layout.
    static func load() throws -> [Self] {
        guard let url = Bundle.main.url(forResource: "ShortcutGuideSteps", withExtension: "json") else {
            throw CocoaError(.fileNoSuchFile)
        }
        return try JSONDecoder().decode([Self].self, from: Data(contentsOf: url))
    }
}

struct AppIconShortcutGuide: View {
    let icon: AppIcon
    private static let steps = (try? ShortcutGuideStep.load()) ?? []

    var body: some View {
        Form {
            Section {
                VStack(spacing: 12) {
                    AppIconPreview(icon: icon, size: 88)
                    Text(icon.shortcutName).font(.headline)
                }
                .frame(maxWidth: .infinity).padding(.vertical, 12)
                ShareLink(item: Image(icon.previewAsset), preview: SharePreview(icon.shortcutName, image: Image(icon.previewAsset))) {
                    Label(String(localized: "Export icon"), systemImage: "square.and.arrow.up")
                }
            } footer: {
                Text("export.note", tableName: "ShortcutGuide")
            }
            Section {
                ForEach(Array(Self.steps.enumerated()), id: \.element.id) { index, step in
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            Text(index + 1, format: .number)
                                .font(.subheadline.weight(.bold)).monospacedDigit()
                                .foregroundStyle(AlbumTheme.accent)
                            Text(LocalizedStringKey(step.id + ".title"), tableName: "ShortcutGuide")
                                .font(.headline)
                        }
                        .accessibilityElement(children: .combine)
                        .accessibilityAddTraits(.isHeader)
                        Text(LocalizedStringKey(step.id + ".body"), tableName: "ShortcutGuide")
                            .font(.subheadline)
                        screenshot(for: step)
                    }
                    .padding(.vertical, 10)
                    .frame(maxWidth: 520, alignment: .leading)
                    .frame(maxWidth: .infinity)
                }
                if Self.steps.isEmpty {
                    Text(String(localized: "Open Shortcuts, create a shortcut, and add Open App. Choose Private Folder."))
                    Text(String(localized: "Choose Add to Home Screen, enter your name, then tap the icon and choose the exported image from Files."))
                }
            } header: {
                Text("screens.note", tableName: "ShortcutGuide")
                    .font(.footnote).textCase(nil)
            } footer: {
                Text("original.note", tableName: "ShortcutGuide")
            }
        }
        .scrollContentBackground(.hidden).background(AlbumTheme.background)
        .navigationTitle(String(localized: "Set up a named shortcut"))
        .navigationBarTitleDisplayMode(.inline)
    }

    private func screenshot(for step: ShortcutGuideStep) -> some View {
        Image(decorative: "ShortcutGuide/" + step.id)
            .resizable()
            .aspectRatio(step.width / step.height, contentMode: .fit)
            .overlay {
                Canvas { context, size in
                    let scale = size.width / step.width
                    for ring in step.rings {
                        let rect = CGRect(x: ring.x * scale, y: ring.y * scale,
                                          width: ring.width * scale, height: ring.height * scale)
                        let outline = Path(ellipseIn: rect)
                        context.stroke(outline, with: .color(.black.opacity(0.75)), lineWidth: 4.5)
                        context.stroke(outline, with: .color(Color(red: 1, green: 0.82, blue: 0.35)), lineWidth: 2.5)
                    }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 9))
            .accessibilityHidden(true)
    }
}
