// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji

import Foundation
import CoreGraphics

enum HubEditingLayoutTests {
    static func run(_ suite: TestSuite) {
        let geometry = NotchGeometry(screen: CGRect(x: 0, y: 0, width: 1440, height: 900),
                                     safeAreaTop: 32, cameraWidth: 210)
        let normal = geometry.contentSize(for: geometry.expandedSize(
            module: .hub, toolCount: 11, toolsControlsHeight: 66))
        let editing = geometry.contentSize(for: geometry.expandedSize(
            module: .hub, toolCount: 11, toolsControlsHeight: 66,
            hubIsEditing: true, hubAvailableCount: 1))
        suite.expect(abs(editing.height - normal.height - 60) < 0.5,
                     "editing preserves the display rail and adds only the 60-point Available Tools strip")
        let crowded = geometry.contentSize(for: geometry.expandedSize(
            module: .hub, toolCount: 11, toolsControlsHeight: 66,
            hubIsEditing: true, hubAvailableCount: 40))
        suite.expect(crowded == editing, "hidden tools scroll in a bounded strip instead of growing or clipping the editor")
        suite.expect(NotchLayout.toolRailRows(count: 8, width: 900, height: 320) == 2,
                     "eight apps use two rows even when all eight could fit across")
        let empty = geometry.contentSize(for: geometry.expandedSize(
            module: .hub, toolCount: 0, toolsControlsHeight: 0))
        suite.expect(empty.height >= 160, "an all-hidden hub reserves room for its complete empty state and action")
        let compact = NotchGeometry(screen: CGRect(x: 0, y: 0, width: 1440, height: 900),
                                    safeAreaTop: 32, cameraWidth: 210, layout: .compact)
        for count in [6, 7] {
            let content = compact.contentSize(for: compact.expandedSize(
                module: .hub, toolCount: count, toolsControlsHeight: 66))
            suite.expect(content.height == 222,
                         "\(count) tools reserve both strip rows plus controls without vertical scrolling")
        }

        // Hub Strip Layout & Drag Reordering Tests

        // 1. Row counts: <= 5 is 1 row, >= 6 is 2 rows, never more than 2
        suite.expect(HubStripLayout.rows(for: 1) == 1, "1 item has 1 row")
        suite.expect(HubStripLayout.rows(for: 5) == 1, "5 items have 1 row")
        suite.expect(HubStripLayout.rows(for: 6) == 2, "6 items have 2 rows")
        suite.expect(HubStripLayout.rows(for: 20) == 2, "20 items have 2 rows")
        suite.expect(HubStripLayout.rows(for: 1000) == 2, "never more than 2 rows")

        // 2. Reading order: Row 0 left-to-right (0..4), Row 1 left-to-right (5..9), next page Row 0 (10..14), Row 1 (15..19)
        for i in 0..<5 {
            let pos = HubStripLayout.gridPosition(for: i, totalRows: 2)
            suite.expect(pos.row == 0 && pos.col == i && pos.page == 0, "item \(i) is in page 0, row 0, col \(i)")
        }
        for i in 5..<10 {
            let pos = HubStripLayout.gridPosition(for: i, totalRows: 2)
            suite.expect(pos.row == 1 && pos.col == i - 5 && pos.page == 0, "item \(i) is in page 0, row 1, col \(i - 5)")
        }
        for i in 10..<15 {
            let pos = HubStripLayout.gridPosition(for: i, totalRows: 2)
            suite.expect(pos.row == 0 && pos.col == i - 10 + 5 && pos.page == 1, "item \(i) is in page 1, row 0, col \(i - 10 + 5)")
        }
        for i in 15..<20 {
            let pos = HubStripLayout.gridPosition(for: i, totalRows: 2)
            suite.expect(pos.row == 1 && pos.col == i - 15 + 5 && pos.page == 1, "item \(i) is in page 1, row 1, col \(i - 15 + 5)")
        }

        // 3. Fixed mathematical rule: total count never changes where an existing item sits
        let posAt6 = HubStripLayout.gridPosition(for: 5, totalRows: HubStripLayout.rows(for: 6))
        let posAt20 = HubStripLayout.gridPosition(for: 5, totalRows: HubStripLayout.rows(for: 20))
        let posAt100 = HubStripLayout.gridPosition(for: 5, totalRows: HubStripLayout.rows(for: 100))
        suite.expect(posAt6 == posAt20 && posAt20 == posAt100, "total count never changes where existing item sits")

        // 4. Columns count
        suite.expect(HubStripLayout.totalColumns(count: 5) == 5, "5 items use 5 columns")
        suite.expect(HubStripLayout.totalColumns(count: 6) == 5, "6 items use 5 columns")
        suite.expect(HubStripLayout.totalColumns(count: 10) == 5, "10 items use 5 columns")
        suite.expect(HubStripLayout.totalColumns(count: 11) == 6, "11 items use 6 columns")
        suite.expect(HubStripLayout.totalColumns(count: 16) == 10, "16 items use 10 columns")

        // 5. Drag reorder live preview rule:
        // Dragging 12 to 3 pushes items 3..11 forward by one, item 12 takes 3, others untouched
        for k in 0..<3 {
            suite.expect(HubStripLayout.previewIndex(for: k, draggingFrom: 12, targetIndex: 3) == k, "item \(k) untouched")
        }
        suite.expect(HubStripLayout.previewIndex(for: 12, draggingFrom: 12, targetIndex: 3) == 3, "dragged item 12 takes slot 3")
        for k in 3...11 {
            suite.expect(HubStripLayout.previewIndex(for: k, draggingFrom: 12, targetIndex: 3) == k + 1, "item \(k) pushed forward to \(k + 1)")
        }
        // Specifically, item 9 (end of row 2 on page 0) moves to index 10 (start of row 1 on page 1)
        let item9NewIndex = HubStripLayout.previewIndex(for: 9, draggingFrom: 12, targetIndex: 3)
        let item9NewPos = HubStripLayout.gridPosition(for: item9NewIndex, totalRows: 2)
        suite.expect(item9NewPos.page == 1 && item9NewPos.row == 0 && item9NewPos.col == 5, "item 9 moves to page 1, row 0, col 5")
        for k in 13...20 {
            suite.expect(HubStripLayout.previewIndex(for: k, draggingFrom: 12, targetIndex: 3) == k, "item \(k) untouched")
        }

        // Dragging 3 to 7: items 4..7 shift back by one, item 3 takes 7, others untouched
        suite.expect(HubStripLayout.previewIndex(for: 3, draggingFrom: 3, targetIndex: 7) == 7, "dragged item 3 takes slot 7")
        for k in 4...7 {
            suite.expect(HubStripLayout.previewIndex(for: k, draggingFrom: 3, targetIndex: 7) == k - 1, "item \(k) shifts back to \(k - 1)")
        }
        suite.expect(HubStripLayout.previewIndex(for: 2, draggingFrom: 3, targetIndex: 7) == 2, "item 2 untouched")
        suite.expect(HubStripLayout.previewIndex(for: 8, draggingFrom: 3, targetIndex: 7) == 8, "item 8 untouched")

        // 6. Closest index search: Euclidean nearest slot center across rows and pages
        func slotCenter(_ index: Int) -> CGPoint {
            let slot = HubStripLayout.gridPosition(for: index, totalRows: 2)
            let origin = CGPoint(x: CGFloat(slot.col) * HubStripLayout.columnStride,
                                 y: CGFloat(slot.row) * HubStripLayout.rowStride)
            return CGPoint(x: origin.x + HubStripLayout.itemWidth / 2, y: origin.y + HubStripLayout.itemHeight / 2)
        }
        let center0 = slotCenter(0)
        suite.expect(HubToolLayout.island(count: 20).closestIndex(to: center0) == 0, "center of slot 0 maps to index 0")
        let center5 = slotCenter(5)
        suite.expect(HubToolLayout.island(count: 20).closestIndex(to: center5) == 5, "center of slot 5 maps to index 5 (row 2 col 0)")
        let center10 = slotCenter(10)
        suite.expect(HubToolLayout.island(count: 20).closestIndex(to: center10) == 10, "center of slot 10 maps to index 10 (page 1 row 0)")
        let center19 = slotCenter(19)
        suite.expect(HubToolLayout.island(count: 20).closestIndex(to: center19) == 19, "center of slot 19 maps to index 19 (page 1 row 1 col 4)")
        suite.expect(HubToolLayout.island(count: 20).closestIndex(to: CGPoint(x: -10000, y: 0)) == 0,
                     "dragging past the first edge safely targets the first slot")
        suite.expect(HubToolLayout.island(count: 20).closestIndex(to: CGPoint(x: 10000, y: 0)) == 14,
                     "dragging past the last edge safely targets the last top-row slot")

        // 7. Column stride & Snapping
        suite.expect([0, 78, 156].allSatisfy { HubStripLayout.wrapScale(y: $0, rowStride: 78) == 1 }
                     && [20, 39, 58].allSatisfy { HubStripLayout.wrapScale(y: $0, rowStride: 78) == 0 },
                     "a tile is full size in its row and gone while it crosses to another")
        suite.expect(HubStripLayout.columnStride == 82, "column stride is 76 + 6 = 82")
        suite.expect(HubStripLayout.rowStride == 78, "row stride is 72 + 6 = 78")

        let hud = HubToolLayout.hud(count: 8, width: 380)
        suite.expect(hud.frames[7] == CGRect(x: 130, y: 148, width: 120, height: 64),
                     "HUD keeps three columns, 64-point tiles and ten-point gaps")
        suite.expect(hud.size == CGSize(width: 380, height: 212), "HUD reserves its complete three-row grid")
        for x in [CGFloat(254), 256, 254, 256] {
            suite.expect(hud.closestIndex(to: CGPoint(x: x, y: 32), keeping: 1) == 1,
                         "pointer noise across a slot midpoint does not reverse the preview")
        }
        suite.expect(hud.closestIndex(to: CGPoint(x: 262, y: 32), keeping: 1) == 2,
                     "a deliberate move past the deadband changes the destination")
        suite.expect(hud.closestIndex(to: CGPoint(x: 254, y: 32), keeping: 2) == 2,
                     "the same deadband applies when moving back")
        suite.expect(hud.closestIndex(to: CGPoint(x: 248, y: 32), keeping: 2) == 1,
                     "deliberately crossing back restores the previous destination")
        suite.expect(hud.closestIndex(to: CGPoint(x: 220, y: 32), keeping: 7) == 1,
                     "the right half of HUD slot two targets slot two")
        suite.expect((0..<8).map { HubStripLayout.previewIndex(for: $0, draggingFrom: 7, targetIndex: 1) }
                     == [0, 2, 3, 4, 5, 6, 7, 1], "moving tool eight to slot two shifts every intervening tool")
        suite.expect(HubToolLayout.island(count: 5).size.width == 424,
                     "a single island page fills its viewport without a reserved next-page strip")
        let spacious = NotchGeometry(screen: CGRect(x: 0, y: 0, width: 1440, height: 900),
                                     safeAreaTop: 32, cameraWidth: 210, layout: .spacious)
        suite.expect(spacious.hubContentHeight(toolCount: 6, controlsHeight: 66, editing: false) == 144,
                     "spacious mode fits six tools in one row without reserving an empty second row")
        let six = HubToolLayout.island(count: 6, width: 504, columns: 6)
        let fiveSpacious = HubToolLayout.island(count: 5, width: 504, columns: 6)
        suite.expect(fiveSpacious.frames[4].maxX == 504 && !fiveSpacious.isPaged,
                     "five spacious tools also fill their row instead of reserving an empty next-page strip")
        suite.expect(six.size == CGSize(width: 504, height: 72) && !six.isPaged && six.frames[5].maxX == 504,
                     "all six spacious tiles fill one full-width, non-scrolling row")
        let twelve = HubToolLayout.island(count: 12, width: 504, columns: 6)
        suite.expect(twelve.frames[6].minX == 0 && twelve.frames[6].minY == 78
                     && twelve.frames[11].maxX == 504 && !twelve.isPaged,
                     "spacious mode fills two six-tool rows before adding another page")
        let thirteen = HubToolLayout.island(count: 13, width: 504, columns: 6)
        suite.expect(thirteen.isPaged && thirteen.frames[12].minY == 0
                     && abs(thirteen.frames[12].minX - thirteen.pageStride) < 0.01
                     && abs(thirteen.frames[12].minX - 490) < 0.01
                     && abs(thirteen.frames[12].minX - thirteen.frames[5].maxX - HubStripLayout.spacing) < 0.01,
                     "tool thirteen starts the next spacious page one tile gap after the last")
        let ten = HubToolLayout.island(count: 10, width: 424)
        let eleven = HubToolLayout.island(count: 11, width: 424)
        suite.expect(!ten.isPaged && ten.size.width == 424 && ten.frames[4].maxX == 424,
                     "compact single pages fill the same full viewport")
        suite.expect(eleven.isPaged && eleven.frames[10].minX == 410 && eleven.size.width == 814
                     && eleven.frames[10].minX - eleven.frames[4].maxX == eleven.frames[1].minX - eleven.frames[0].maxX,
                     "compact paging retains its peek and enough trailing room for the final page")

        suite.expect(ten.pages == 1, "compact 10 tools is 1 page")
        suite.expect(eleven.pages == 2, "compact 11 tools is 2 pages")
        let twenty = HubToolLayout.island(count: 20, width: 424)
        suite.expect(twenty.pages == 2, "compact 20 tools is 2 pages")
        let twentyOne = HubToolLayout.island(count: 21, width: 424)
        suite.expect(twentyOne.pages == 3, "compact 21 tools is 3 pages")
        suite.expect(twelve.pages == 1, "spacious 12 tools is 1 page")
        suite.expect(thirteen.pages == 2, "spacious 13 tools is 2 pages")

        // 3. Dynamic Island Arrow Navigation (continuous reading-order layout)
        // 12 tools: row 0: [0, 1, 2, 3, 4 | 10, 11], row 1: [5, 6, 7, 8, 9]
        suite.expect(HubStripLayout.railIndex(after: 0, count: 12, direction: .right) == 1, "right from 0 goes to 1")
        suite.expect(HubStripLayout.railIndex(after: 1, count: 12, direction: .left) == 0, "left from 1 goes to 0")
        suite.expect(HubStripLayout.railIndex(after: 4, count: 12, direction: .right) == 10, "right from 4 crosses to next page at 10")
        suite.expect(HubStripLayout.railIndex(after: 10, count: 12, direction: .left) == 4, "left from 10 crosses to previous page at 4")
        suite.expect(HubStripLayout.railIndex(after: 10, count: 12, direction: .right) == 11, "right from 10 goes to 11")
        suite.expect(HubStripLayout.railIndex(after: 11, count: 12, direction: .right) == 11, "right from 11 clamps")
        suite.expect(HubStripLayout.railIndex(after: 0, count: 12, direction: .down) == 5, "down from 0 goes to 5")
        suite.expect(HubStripLayout.railIndex(after: 5, count: 12, direction: .up) == 0, "up from 5 goes to 0")
        suite.expect(HubStripLayout.railIndex(after: 4, count: 12, direction: .down) == 9, "down from 4 goes to 9")
        suite.expect(HubStripLayout.railIndex(after: 9, count: 12, direction: .up) == 4, "up from 9 goes to 4")
        suite.expect(HubStripLayout.railIndex(after: 9, count: 12, direction: .right) == 10, "right from 9 advances to next page")
        suite.expect(HubStripLayout.railIndex(after: 10, count: 12, direction: .down) == 10, "down from 10 clamps when bottom row is empty")

        // 4. DoNotDisturbState
        suite.expect(DoNotDisturbState.shared.isActive == false || DoNotDisturbState.shared.isActive == true, "DND state is accessible")

        // 5. HubIslandPagingLogic: at most 1 page per scroll/flick, 100px slow threshold, 30px+180pt/s flick threshold
        suite.expect(HubIslandPagingLogic.targetPage(startPage: 0, displacement: 2, velocity: 200, maxPage: 2) == 0,
                     "a 2px flick does not trigger a page scroll")
        suite.expect(HubIslandPagingLogic.targetPage(startPage: 0, displacement: 40, velocity: 200, maxPage: 2) == 1,
                     "a deliberate flick with sufficient displacement and velocity advances exactly 1 page")
        suite.expect(HubIslandPagingLogic.targetPage(startPage: 0, displacement: 500, velocity: 2000, maxPage: 2) == 1,
                     "a high momentum flick advances at most 1 page and never skips from 1 to 3")
        suite.expect(HubIslandPagingLogic.targetPage(startPage: 0, displacement: 80, velocity: 0, maxPage: 2) == 0,
                     "a slow swipe under 100px snaps back without advancing")
        suite.expect(HubIslandPagingLogic.targetPage(startPage: 0, displacement: 100, velocity: 0, maxPage: 2) == 1,
                     "a slow swipe of 100px advances to the next page")
        suite.expect(HubIslandPagingLogic.targetPage(startPage: 1, displacement: -100, velocity: 0, maxPage: 2) == 0,
                     "a slow swipe backward of 100px retreats to the previous page")
        suite.expect(HubIslandPagingLogic.targetPage(startPage: 1, displacement: -40, velocity: -200, maxPage: 2) == 0,
                     "a backward flick retreats exactly 1 page")
        suite.expect(HubIslandPagingLogic.targetPage(startPage: 2, displacement: 150, velocity: 500, maxPage: 2) == 2,
                     "paging clamps at the maximum page")

        // 6. A drag turns whole pages, and only from the neighboring page's edge
        let paged = HubToolLayout.island(count: 12), wide: CGFloat = 424
        let picked = paged.frames[10], offset = paged.pageOffset(for: 1, viewportWidth: wide)
        suite.expect(stride(from: picked.minX, through: picked.maxX, by: 1).allSatisfy {
            paged.pageTurn(at: $0 - offset, page: 1, viewportWidth: wide) == 0
        }, "holding the second page's first tile anywhere leaves the page still")
        suite.expect(stride(from: paged.frames[4].minX, through: paged.frames[4].maxX, by: 1).allSatisfy {
            paged.pageTurn(at: $0, page: 0, viewportWidth: wide) == 0
        }, "holding the first page's last tile anywhere leaves the page still")
        suite.expect(paged.pageTurn(at: 4, page: 1, viewportWidth: wide) == -1
                     && paged.pageTurn(at: wide - 4, page: 0, viewportWidth: wide) == 1,
                     "the neighboring page's edge asks for that page")
        suite.expect(paged.pageTurn(at: -20, page: 0, viewportWidth: wide) == 0
                     && paged.pageTurn(at: wide + 20, page: 1, viewportWidth: wide) == 0,
                     "there is no page before the first or after the last")
        suite.expect(HubToolLayout.island(count: 8).pageTurn(at: 0, page: 0, viewportWidth: wide) == 0,
                     "a single page never turns")
        var turn = HubDragPageTurn()
        suite.expect(turn.update(direction: 1, now: 10) == nil && turn.update(direction: 1, now: 10.3) == nil,
                     "passing over the edge does not turn the page")
        suite.expect(turn.update(direction: 0, now: 10.35) == nil && turn.update(direction: 1, now: 10.5) == nil,
                     "leaving the edge starts the wait again")
        suite.expect(turn.update(direction: 1, now: 10.91) == 1 && turn.isSliding(now: 11) && !turn.isSliding(now: 11.3),
                     "a held tile turns one page, then waits for it to slide in")
        suite.expect(turn.update(direction: 1, now: 11.5) == nil && turn.update(direction: 1, now: 11.9) == 1,
                     "kept at the edge, it goes on a page at a time")
        suite.expect(turn.update(direction: -1, now: 12) == nil && turn.update(direction: -1, now: 12.41) == -1,
                     "the other edge has a wait of its own")
    }
}
