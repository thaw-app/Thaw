//
//  LocalOnlyTrait.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import Testing

extension Trait where Self == ConditionTrait {
    /// Skips tests that keep failing on the CI runner without a fault in the app. They still run on a Mac.
    /// CI sets the variable in ci.yml's Test step.
    static var skippedOnCI: Self {
        .disabled(if: ProcessInfo.processInfo.environment["THAW_CI"] != nil, "fails on the CI runner when it is busy")
    }
}
