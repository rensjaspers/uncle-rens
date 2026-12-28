import FilterListManager
import Foundation
import NetworkExtension
import SharedModels

extension OperationFailure {
    var message: LocalizedStringResource { FailureDescriber().describe(error) }
}

struct FailureDescriber {
    func describe(_ error: any Error) -> LocalizedStringResource {
        switch error {
        case let failure as FilterListFailure: describe(failure)
        case let error as ConfigurationArchive.ArchiveError: describe(error)
        case let error as NEVPNError: describe(error)
        default: "Something went wrong. Try again."
        }
    }

    func describe(_ failure: FilterListFailure) -> LocalizedStringResource {
        switch failure {
        case .insecureAddress: "Use an address that starts with https://."
        case .unreachable: "The list could not be downloaded. Check your connection."
        case .serverRejected: "The server did not provide the list."
        case .tooLarge: "The list is too large."
        case .notText, .notAFilterList: "This is not a filter list."
        case .noUsableRules: "The list has no rules that work here."
        case .suspiciousShrink: "The new list was much smaller than before, so the previous one stays active."
        case .storageFailed: "The list could not be saved."
        }
    }

    private func describe(_ error: ConfigurationArchive.ArchiveError) -> LocalizedStringResource {
        switch error {
        case .unreadable: "This file does not contain settings from this app."
        case .newerVersion: "This file was made with a newer version of the app."
        case .invalidContents: "This file contains rules that are not valid."
        }
    }

    private func describe(_ error: NEVPNError) -> LocalizedStringResource {
        switch error.code {
        case .configurationReadWriteFailed: "Permission is needed to add the local VPN profile. Try again and choose Allow."
        default: "iOS could not start protection. Try again."
        }
    }
}
