import Foundation
import SwiftUI

public struct Credit: Sendable, Hashable, Identifiable {
    public let name: String
    public let url: URL?
    public let role: String

    public var id: String { name }

    public init(name: String, url: URL? = nil, role: String) {
        self.name = name
        self.url = url
        self.role = role
    }
}

public struct Licence: Sendable, Hashable {
    public struct ThirdParty: Sendable, Hashable, Identifiable {
        public let name: String
        public let version: String
        public let licence: String
        public let url: URL?
        public let text: String?

        public var id: String { name }

        public init(name: String, version: String = "", licence: String, url: URL? = nil, text: String? = nil) {
            self.name = name
            self.version = version
            self.licence = licence
            self.url = url
            self.text = text
        }
    }

    public let text: String
    public let thirdParty: [ThirdParty]

    public init(text: String, thirdParty: [ThirdParty] = []) {
        self.text = text
        self.thirdParty = thirdParty
    }

    public static let fallbackText = "Copyright (c) 2026 Fermium Ltd"

    public static func bundled(resource: String = "LICENSE", in bundle: Bundle = .main, thirdParty: [ThirdParty] = []) -> Licence {
        let text = bundle.url(forResource: resource, withExtension: nil)
            .flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? fallbackText
        return Licence(text: text, thirdParty: thirdParty)
    }
}

struct LicenceSheet: View {
    @Environment(\.dismiss) private var dismiss
    let licence: Licence

    var body: some View {
        VStack(alignment: .trailing, spacing: 12) {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if !licence.thirdParty.isEmpty { packages }
                    Text(licence.text)
                    ForEach(licence.thirdParty.filter { $0.text != nil }) { entry in
                        VStack(alignment: .leading, spacing: 6) {
                            Text(entry.name).font(.headline)
                            Text(entry.text ?? "")
                        }
                    }
                }
                .font(.system(.callout, design: .monospaced))
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            Button("Done") { dismiss() }.keyboardShortcut(.defaultAction)
        }
        .padding(20)
        #if os(macOS)
        .frame(width: 560, height: 420)
        #endif
    }

    private var packages: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Built with these open source packages").font(.system(.callout)).foregroundStyle(.secondary)
            ForEach(licence.thirdParty) { entry in
                HStack {
                    if let url = entry.url { Link(entry.name, destination: url) } else { Text(entry.name) }
                    Spacer()
                    Text(entry.version).foregroundStyle(.secondary)
                    Text(entry.licence).frame(minWidth: 70, alignment: .trailing)
                }
            }
        }
    }
}
