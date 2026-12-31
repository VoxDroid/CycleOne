//
//  InfoViews.swift
//  CycleOne
//

import SwiftUI

struct HelpView: View {
    static let topics = [
        "log", "period", "ring", "estimates", "patterns", "situation", "import", "privacy", "phone",
    ]

    var body: some View {
        Form {
            ForEach(Self.topics, id: \.self) { topic in
                Section {
                    Text(L10n["help.\(topic).text"])
                        .foregroundStyle(Palette.ink)
                } header: {
                    HeaderText(L10n["help.\(topic).title"])
                }
            }
            .listRowBackground(Palette.surface)
        }
        .settingsPage("help.title")
        .accessibilityIdentifier("HelpViewRoot")
    }
}

struct MedicalSource: Identifiable {
    let id: String
    let name: String
    let address: String
}

/// Where the medical numbers in the app come from.
struct SourcesView: View {
    static let sources = [
        MedicalSource(
            id: "bull",
            name: "Bull et al., npj Digital Medicine, 2019",
            address: "https://pmc.ncbi.nlm.nih.gov/articles/PMC6710244"
        ),
        MedicalSource(
            id: "wilcox",
            name: "Wilcox et al., BMJ, 2000",
            address: "https://pmc.ncbi.nlm.nih.gov/articles/PMC27529"
        ),
        MedicalSource(
            id: "figo",
            name: "Munro et al., FIGO, 2018",
            address: "https://doi.org/10.1002/ijgo.12666"
        ),
        MedicalSource(
            id: "nichd",
            name: "NICHD, National Institutes of Health",
            address: "https://www.nichd.nih.gov/health/topics/menstruation/conditioninfo/irregularities"
        ),
        MedicalSource(
            id: "medlineplus",
            name: "MedlinePlus, National Library of Medicine",
            address: "https://medlineplus.gov/ency/article/007496.htm"
        ),
        MedicalSource(
            id: "pain",
            name: "MedlinePlus, painful menstrual periods",
            address: "https://medlineplus.gov/ency/article/003150.htm"
        ),
        MedicalSource(
            id: "lh",
            name: "MedlinePlus, ovulation home test",
            address: "https://medlineplus.gov/ency/article/007062.htm"
        ),
        MedicalSource(
            id: "mayo",
            name: "Mayo Clinic, basal body temperature",
            address: "https://www.mayoclinic.org/tests-procedures/basal-body-temperature/about/home/ovc-20393021"
        ),
        MedicalSource(
            id: "due",
            name: "Johns Hopkins Medicine, calculating a due date",
            address: "https://www.hopkinsmedicine.org/health/wellness-and-prevention/calculating-a-due-date"
        ),
        MedicalSource(
            id: "postpartum",
            name: "Healthdirect Australia, periods while breastfeeding",
            address: "https://www.healthdirect.gov.au/periods-while-breastfeeding"
        ),
        MedicalSource(
            id: "perimenopause",
            name: "Harlow and Paramsothy, Obstetrics and Gynecology Clinics, 2011",
            address: "https://pmc.ncbi.nlm.nih.gov/articles/PMC3232023"
        ),
        MedicalSource(
            id: "methods",
            name: "East Sussex Healthcare NHS Trust",
            address: "https://www.esht.nhs.uk/leaflet/using-the-combined-contraceptive-pill-patch-or-ring-"
                + "also-known-as-combined-hormonal-contraception-chc/"
        ),
    ]

    var body: some View {
        Form {
            Group {
                Section {
                    Text(L10n["sources.intro"])
                        .foregroundStyle(Palette.ink)
                }
                ForEach(Self.sources) { source in
                    Section {
                        Text(L10n["sources.\(source.id)"])
                            .foregroundStyle(Palette.ink)
                        if let url = URL(string: source.address) {
                            Link(source.name, destination: url)
                                .font(.subheadline)
                        }
                    }
                }
            }
            .listRowBackground(Palette.surface)
        }
        .settingsPage("sources.title")
        .accessibilityIdentifier("SourcesViewRoot")
    }
}

struct AboutView: View {
    static var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
    }

    static let links = [
        ("about.source_code", "https://github.com/VoxDroid/CycleOne"),
        ("about.report_problem", "https://github.com/VoxDroid/CycleOne/issues"),
        ("about.email", "mailto:izeno.contact@gmail.com"),
        ("about.rate", "https://apps.apple.com/app/id6742514330?action=write-review"),
    ]

    var body: some View {
        Form {
            Group {
                Section {
                    HStack(spacing: 16) {
                        Image("AppLogo")
                            .resizable()
                            .scaledToFit()
                            .frame(width: 64, height: 64)
                            .clipShape(.rect(cornerRadius: 14, style: .continuous))
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("CycleOne")
                                .font(.title3.bold())
                            Text(L10n.format("about.version", Self.version))
                                .font(.subheadline)
                                .foregroundStyle(Palette.inkSoft)
                        }
                    }
                    Text(L10n["about.text"])
                }
                .foregroundStyle(Palette.ink)
                Section {
                    ForEach(Self.links, id: \.0) { key, address in
                        if let url = URL(string: address) {
                            Link(L10n[key], destination: url)
                        }
                    }
                } footer: {
                    FooterText(L10n["about.copyright"])
                }
            }
            .listRowBackground(Palette.surface)
        }
        .settingsPage("about.title")
        .accessibilityIdentifier("AboutViewRoot")
    }
}
