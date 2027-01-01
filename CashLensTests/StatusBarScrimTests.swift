//
//  StatusBarScrimTests.swift
//  CashLensTests
//

import Testing
@testable import CashLens

struct StatusBarScrimTests {

    @Test func opaqueBandCoversADynamicIslandWhenTheReaderReportsZero() {
        // An overlay reader can report a zero top inset. A 20pt floor
        // covered the SE status bar and left the clock on taller phones
        // sitting on top of scrolled amounts.
        #expect(StatusBarScrimLayout.opaqueHeight(readerTop: 0, windowTop: 59) == 65)
    }

    @Test func opaqueBandUsesTheLargerInset() {
        #expect(StatusBarScrimLayout.opaqueHeight(readerTop: 62, windowTop: 59) == 68)
    }

    @Test func noBandWhenTheStatusBarIsHidden() {
        #expect(StatusBarScrimLayout.opaqueHeight(readerTop: 0, windowTop: 0) == 0)
    }
}
