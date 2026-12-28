import SharedModels
import SwiftUI

extension FilterCategory {
    var title: LocalizedStringResource {
        switch self {
        case .adsAndTrackers: "Ads and trackers"
        case .harmfulSites: "Extra scam protection"
        case .socialMedia: "Social media"
        case .gambling: "Gambling"
        case .adultContent: "Porn"
        }
    }

    var explanation: LocalizedStringResource {
        switch self {
        case .adsAndTrackers: "Ads in apps and on websites, and companies that follow what you do."
        case .harmfulSites: "Stops more fake websites, phishing and harmful software. Ads and trackers already stops some of these."
        case .socialMedia: "Facebook, Instagram, TikTok, Snapchat, X and others. Their apps stop working too. WhatsApp keeps working."
        case .gambling: "Online casinos, betting sites and lotteries."
        case .adultContent: "Websites with porn and other sexual content."
        }
    }

    var symbolName: String {
        switch self {
        case .adsAndTrackers: "megaphone.fill"
        case .harmfulSites: "exclamationmark.shield.fill"
        case .socialMedia: "bubble.left.and.bubble.right.fill"
        case .gambling: "dice.fill"
        case .adultContent: "eye.slash.fill"
        }
    }

    var tint: Color {
        switch self {
        case .adsAndTrackers: .blue
        case .harmfulSites: .red
        case .socialMedia: .purple
        case .gambling: .orange
        case .adultContent: .pink
        }
    }
}
