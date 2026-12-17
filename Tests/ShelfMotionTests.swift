import Foundation

func runShelfMotionTests() {
    section("Shelf motion")

    func near(_ a: Double, _ b: Double) -> Bool {
        abs(a - b) < 1e-9
    }

    let open = ShelfMotion.plan(.opening, height: 140, reduceMotion: false)
    expect(near(open.fromOffset, 42) && near(open.toOffset, 0), true,
           "motion: open starts 30% below rest")
    expect(near(open.fromOpacity, 0) && near(open.toOpacity, 1), true,
           "motion: open fades from 0 to 1")
    expect(near(open.duration, 0.16) && open.timing == .easeOut, true,
           "motion: open lasts 0.16 s ease-out")

    let close = ShelfMotion.plan(.closing, height: 140, reduceMotion: false)
    expect(near(close.fromOffset, 0) && near(close.toOffset, 42), true,
           "motion: close ends 30% below rest")
    expect(near(close.fromOpacity, 1) && near(close.toOpacity, 0), true,
           "motion: close fades from 1 to 0")
    expect(near(close.duration, 0.12) && close.timing == .easeIn, true,
           "motion: close lasts 0.12 s")

    let reopen = ShelfMotion.plan(.opening, height: 140, reduceMotion: false,
                                  from: (offset: 21, opacity: 0.5))
    expect(near(reopen.fromOffset, 21) && near(reopen.fromOpacity, 0.5)
           && near(reopen.toOffset, 0) && near(reopen.toOpacity, 1), true,
           "motion: reopen starts where it is")

    let reducedOpen = ShelfMotion.plan(.opening, height: 140, reduceMotion: true)
    let reducedClose = ShelfMotion.plan(.closing, height: 140, reduceMotion: true)
    expect(near(reducedOpen.fromOffset, 0) && near(reducedOpen.toOffset, 0), true,
           "motion: reduce motion open stays put")
    expect(near(reducedClose.fromOffset, 0) && near(reducedClose.toOffset, 0), true,
           "motion: reduce motion close stays put")
    expect(near(reducedOpen.fromOpacity, open.fromOpacity)
           && near(reducedOpen.toOpacity, open.toOpacity)
           && near(reducedOpen.duration, open.duration) && reducedOpen.timing == open.timing
           && near(reducedClose.fromOpacity, close.fromOpacity)
           && near(reducedClose.toOpacity, close.toOpacity)
           && near(reducedClose.duration, close.duration) && reducedClose.timing == close.timing,
           true, "motion: reduce motion keeps fade timing")
}
