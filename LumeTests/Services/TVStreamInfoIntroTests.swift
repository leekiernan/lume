@testable import Lume
import Testing

struct TVStreamInfoIntroTests {
    @Test func `a stream's first reveal shows the chips beside the title, later ones don't`() {
        var intro = TVStreamInfoIntro()
        #expect(intro.placement(for: "a") == .besideTitle)

        intro.finish("a")
        #expect(intro.placement(for: "a") == .infoPanel)
    }

    @Test func `a new stream gets its introduction, and so does one zapped back to`() {
        var intro = TVStreamInfoIntro()
        intro.finish("a")
        #expect(intro.placement(for: "b") == .besideTitle)

        intro.finish("b")
        #expect(intro.placement(for: "a") == .besideTitle)
        #expect(intro.placement(for: "b") == .infoPanel)
    }
}
