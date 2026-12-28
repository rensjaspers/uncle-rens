import Foundation
import SharedModels

public struct FilterListCatalog: Sendable {
    public let builtInLists: [FilterListSource]

    public init() {
        builtInLists = Self.makeBuiltInLists()
    }

    public func findSources(for configuration: AppConfiguration) -> [FilterListSource] {
        builtInLists + configuration.customLists
    }

    public func findEnabledSources(for configuration: AppConfiguration) -> [FilterListSource] {
        findSources(for: configuration).filter { configuration.enabledListIDs.contains($0.id) }
    }

    public func findName(forListID id: String, configuration: AppConfiguration) -> String? {
        findSources(for: configuration).first { $0.id == id }?.name
    }

    public func findListIDs(in category: FilterCategory) -> Set<String> {
        switch category {
        case .adsAndTrackers:
            ["hagezi-normal", "hagezi-pro", "oisd-small", "oisd-big", "adguard-dns", "stevenblack", "easyprivacy"]
        case .harmfulSites, .socialMedia, .gambling, .adultContent: [findRecommendedListID(for: category)]
        }
    }

    public func findRecommendedListID(for category: FilterCategory) -> String {
        switch category {
        case .adsAndTrackers: "hagezi-normal"
        case .harmfulSites: "hagezi-threats"
        case .socialMedia: "hagezi-social"
        case .gambling: "hagezi-gambling"
        case .adultContent: "hagezi-nsfw"
        }
    }

    private static func makeBuiltInLists() -> [FilterListSource] {
        [makeHageziList(id: "hagezi-normal", name: "HaGeZi Multi Normal", file: "multi")] + makeCategoryLists() + [
            makeHageziList(id: "hagezi-pro", name: "HaGeZi Multi Pro", file: "pro"),
            makeOISDList(id: "oisd-small", name: "OISD Small", host: "small"),
            makeOISDList(id: "oisd-big", name: "OISD Big", host: "big"),
            makeAdGuardList(), makeStevenBlackList(), makeEasyPrivacyList()
        ]
    }

    private static func makeCategoryLists() -> [FilterListSource] {
        [
            makeHageziList(id: "hagezi-threats", name: "HaGeZi Threat Intelligence Medium", file: "tif.medium"),
            makeHageziList(id: "hagezi-social", name: "HaGeZi Social Networks", file: "social"),
            makeHageziList(id: "hagezi-gambling", name: "HaGeZi Gambling Medium", file: "gambling.medium"),
            makeHageziList(id: "hagezi-nsfw", name: "HaGeZi NSFW", file: "nsfw")
        ]
    }

    private static func makeOISDList(id: String, name: String, host: String) -> FilterListSource {
        makeList(
            id: id, name: name, addresses: ["https://\(host).oisd.nl"], homepage: "https://oisd.nl",
            license: "GPL-3.0")
    }

    private static func makeAdGuardList() -> FilterListSource {
        makeList(
            id: "adguard-dns", name: "AdGuard DNS Filter",
            addresses: ["https://adguardteam.github.io/HostlistsRegistry/assets/filter_1.txt"],
            homepage: "https://github.com/AdguardTeam/AdGuardSDNSFilter", license: "GPL-3.0")
    }

    private static func makeStevenBlackList() -> FilterListSource {
        makeList(
            id: "stevenblack", name: "StevenBlack Hosts",
            addresses: [
                "https://raw.githubusercontent.com/StevenBlack/hosts/master/hosts",
                "https://cdn.jsdelivr.net/gh/StevenBlack/hosts@master/hosts"
            ],
            homepage: "https://github.com/StevenBlack/hosts", license: "MIT and others")
    }

    private static func makeEasyPrivacyList() -> FilterListSource {
        makeList(
            id: "easyprivacy", name: "EasyPrivacy", addresses: ["https://easylist.to/easylist/easyprivacy.txt"],
            homepage: "https://easylist.to", license: "GPL-3.0 / CC BY-SA 3.0")
    }

    private static func makeHageziList(id: String, name: String, file: String) -> FilterListSource {
        let addresses = [
            "https://raw.githubusercontent.com/hagezi/dns-blocklists/main/adblock/\(file).txt",
            "https://gitlab.com/hagezi/mirror/-/raw/main/dns-blocklists/adblock/\(file).txt",
            "https://cdn.jsdelivr.net/gh/hagezi/dns-blocklists@latest/adblock/\(file).txt"
        ]
        return makeList(
            id: id, name: name, addresses: addresses, homepage: "https://github.com/hagezi/dns-blocklists",
            license: "GPL-3.0")
    }

    private static func makeList(
        id: String, name: String, addresses: [String], homepage: String, license: String
    ) -> FilterListSource {
        FilterListSource(
            id: id, name: name, kind: .builtIn, urls: addresses.compactMap(URL.init(string:)),
            homepage: URL(string: homepage), license: license)
    }
}
