//
//  CapturePeerSigning.swift
//  Project: Thaw
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import LightweightCodeRequirements
import Security

public enum CapturePeerSigning {
    enum Failure: Error {
        case missingExecutable(URL)
        case security(OSStatus)
        case missingCodeDirectoryHash(URL)
    }

    /// Identifies the executable in the expected peer bundle, including ad-hoc builds.
    /// XPC checks the running peer against the requirement before delivering its messages.
    public static func requirement(for bundleURL: URL) throws -> ProcessCodeRequirement {
        guard let architectures = Bundle(url: bundleURL)?.executableArchitectures, !architectures.isEmpty else {
            throw Failure.missingExecutable(bundleURL)
        }

        // The app and service can run different slices of a universal build under Rosetta.
        let hashes = try architectures.map { try codeDirectoryHash(for: bundleURL, architecture: $0) }
        return try ProcessCodeRequirement.allOf {
            CodeDirectoryHash.in(hashes)
        }
    }

    private static func codeDirectoryHash(for bundleURL: URL, architecture: NSNumber) throws -> Data {
        var code: SecStaticCode?
        let attributes = [kSecCodeAttributeArchitecture as String: architecture] as CFDictionary
        let createStatus = SecStaticCodeCreateWithPathAndAttributes(bundleURL as CFURL, [], attributes, &code)
        guard createStatus == errSecSuccess, let code else {
            throw Failure.security(createStatus)
        }

        var information: CFDictionary?
        let readStatus = SecCodeCopySigningInformation(code, [], &information)
        guard readStatus == errSecSuccess else {
            throw Failure.security(readStatus)
        }
        guard let info = information as? [String: Any],
              let hash = info[kSecCodeInfoUnique as String] as? Data,
              !hash.isEmpty
        else {
            throw Failure.missingCodeDirectoryHash(bundleURL)
        }
        return hash
    }
}
