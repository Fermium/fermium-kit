import FermiumCore
import SwiftUI

public struct AboutView<Extra: View>: View {
    public static var companyURL: URL { URL(string: "https://find-and-update.company-information.service.gov.uk/company/12425065")! }

    private let identity: AppIdentity
    private let icon: Image
    private let updates: UpdateControls?
    private let licence: Licence
    private let credits: [Credit]
    private let extra: Extra
    @State private var showLicence = false
    @State private var checks: Bool
    @State private var installs: Bool

    public init(identity: AppIdentity, icon: Image, updates: UpdateControls?, licence: Licence, credits: [Credit] = [],
                @ViewBuilder extra: () -> Extra = { EmptyView() }) {
        self.identity = identity
        self.icon = icon
        self.updates = updates
        self.licence = licence
        self.credits = credits
        self.extra = extra()
        _checks = State(initialValue: updates?.checksAutomatically ?? true)
        _installs = State(initialValue: updates?.installsAutomatically ?? false)
    }

    var showsUpdateRows: Bool { updates != nil }

    var versionText: String { "Version \(identity.version) (\(identity.build))" }

    public var body: some View {
        VStack(spacing: 0) {
            icon
                .resizable()
                .frame(width: 96, height: 96)
                .accessibilityHidden(true)
            Text(identity.name).font(.title.weight(.semibold)).padding(.top, 12)
            Text(versionText).font(.callout).foregroundStyle(.secondary).textSelection(.enabled).padding(.top, 6)

            if let updates {
                VStack(alignment: .leading, spacing: 6) {
                    Toggle("Check for updates automatically", isOn: $checks)
                        .onChange(of: checks) { _, on in updates.checksAutomatically = on }
                    Toggle("Install updates automatically", isOn: $installs)
                        .onChange(of: installs) { _, on in updates.installsAutomatically = on }
                        .disabled(!checks)
                }
                #if os(macOS)
                .toggleStyle(.checkbox)
                #endif
                .padding(.top, 18)
                Button("Check for Updates\u{2026}") { updates.checkForUpdates() }.padding(.top, 10)
            }

            extra

            VStack(spacing: 2) {
                Text("\u{00A9} 2026 Fermium Ltd")
                Link("Company number 12425065", destination: Self.companyURL).font(.callout)
            }
            .padding(.top, 18)

            if !credits.isEmpty {
                VStack(spacing: 2) {
                    ForEach(credits) { credit in
                        HStack(spacing: 6) {
                            if let url = credit.url { Link(credit.name, destination: url) } else { Text(credit.name) }
                            Text(credit.role).foregroundStyle(.secondary)
                        }
                        .font(.callout)
                    }
                }
                .padding(.top, 14)
            }

            Button("Licence") { showLicence = true }.padding(.top, 14)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(30)
        #if os(macOS)
        .frame(width: 480)
        #endif
        .sheet(isPresented: $showLicence) { LicenceSheet(licence: licence) }
    }
}
