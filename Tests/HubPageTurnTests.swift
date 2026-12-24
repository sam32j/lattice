// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Samuel Ji

import CoreGraphics

enum HubPageTurnTests {
    static func run(_ suite: TestSuite) {
        panel(suite)
        let small = CGSize(width: 420, height: 222), tall = CGSize(width: 420, height: 640)
        let rest = HubPageTurn(page: "root", size: small)
        suite.expect(rest.drawn.map(\.page) == ["root"] && !rest.isWaiting, "a page at rest is drawn alone")

        var turn = rest.turned(to: "ai", size: tall, animated: true, keepsLeaving: true)
        suite.expect(turn.shown == "root" && turn.isWaiting,
                     "the page being left stays at full strength until the next one is laid out")
        suite.expect(turn.drawn.map(\.page) == ["root", "ai"], "the arriving page is drawn over the one being left")
        suite.expect(turn.drawn.map(\.size) == [small, tall], "the page being left keeps its own size")
        suite.expect(turn.turned(to: "ai", size: tall, animated: true, keepsLeaving: true) == turn,
                     "drawing the same page again changes nothing")

        turn.finish("ai")
        suite.expect(turn.leaving != nil, "a page not yet shown cannot end the trade")
        turn.show()
        suite.expect(turn.shown == "ai" && turn.drawn.count == 2, "both are drawn while they fade")
        let grown = turn.turned(to: "ai", size: small, animated: true, keepsLeaving: true)
        suite.expect(grown.leaving == turn.leaving && grown.shown == "ai" && grown.current.size == small,
                     "a resize mid-fade leaves the fade alone")

        var back = turn.turned(to: "root", size: small, animated: true, keepsLeaving: true)
        suite.expect(back.drawn.map(\.page) == ["ai", "root"] && back.shown == "ai",
                     "turning back mid-fade continues from what is on screen")
        back.finish("ai")
        suite.expect(back.drawn.count == 2, "the end of an overtaken fade removes nothing")
        back.show(); back.finish("root")
        suite.expect(back.drawn.map(\.page) == ["root"], "the page left is gone once the fade is over")

        let reversed = rest.turned(to: "ai", size: tall, animated: true, keepsLeaving: true)
            .turned(to: "root", size: small, animated: true, keepsLeaving: true)
        suite.expect(reversed.drawn.map(\.page) == ["root"] && !reversed.isWaiting,
                     "turning back before the fade began leaves nothing behind")

        let direct = rest.turned(to: "ai", size: tall, animated: false, keepsLeaving: true)
        suite.expect(direct.drawn.map(\.page) == ["ai"] && !direct.isWaiting, "an unseen change lands at once")
        let tools = direct.turned(to: "system", size: small, animated: true, keepsLeaving: false)
        suite.expect(tools.drawn.map(\.page) == ["system"] && tools.isWaiting,
                     "two tools are never mounted together; the next one fades in alone")
    }

    private static func panel(_ suite: TestSuite) {
        for (from, to) in [(380.0, 640.0), (640.0, 380.0)] as [(CGFloat, CGFloat)] {
            var spring = HubPanelSpring(from, target: to), heights = [from]
            for _ in 0..<120 where !spring.settled { spring.advance(1.0 / 120); heights.append(spring.value) }
            let steps = zip(heights, heights.dropFirst()).map { ($1 - $0) * (to > from ? 1 : -1) }
            suite.expect(spring.settled && spring.value == to && heights.count < 72 && steps.allSatisfy { $0 >= 0 },
                         "the panel reaches the next page's height in half a second and never swings past it")
            suite.expect(zip(steps, steps.dropFirst().dropLast()).allSatisfy { abs($1 - $0) < 6 }, "it gathers and loses speed without a jolt")
        }
        var coarse = HubPanelSpring(380, target: 640), fine = coarse
        for _ in 0..<6 { coarse.advance(1.0 / 60) }
        for _ in 0..<12 { fine.advance(1.0 / 120) }
        suite.expect(abs(coarse.value - fine.value) < 0.001, "it moves alike on any display")
        let turned = HubPanelSpring(fine.value, target: 500, velocity: fine.velocity)
        suite.expect(turned.velocity > 0, "sent elsewhere on its way, it keeps its speed")
        for target in [fine.value + 4, 550, 640, 300] as [CGFloat] {
            var closer = HubPanelSpring(fine.value, target: target, velocity: fine.velocity)
            let ahead = target > fine.value, furthest = (0..<240).map { _ in closer.advance(1.0 / 120); return closer.value }
            suite.expect(closer.settled && (!ahead || furthest.max()! <= target), "a nearer height is not passed at the speed meant for a further one")
        }
        fine.advance(.nan)
        suite.expect(fine.value.isFinite, "a broken clock moves nothing")
    }
}
