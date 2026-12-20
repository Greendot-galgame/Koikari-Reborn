// Compiles the actual UI input/layout policies, without game resources or SwiftUI.
import Foundation

@main struct ReadingUITests {
  static func main() {
    var assertions = 0
    func check(_ result: Bool, _ message: String) {
      precondition(result, message)
      assertions += 1
    }

    let ready = ReadingEligibility(
      active: true, hasScene: true, title: false, messageVisible: true)
    check(ready.canHide, "A settled reading page may hide its interface")
    check(ready.canOfferHide, "A settled reading page offers hiding")
    check(!ReadingEligibility().canHide, "No scene must never enable hiding")
    let blockers: [(WritableKeyPath<ReadingEligibility, Bool>, Bool)] = [
      (\.active, false), (\.hasScene, false), (\.title, true), (\.finished, true),
      (\.blocked, true), (\.messageVisible, false), (\.hasChoices, true), (\.hasVideo, true),
      (\.hasCredits, true), (\.hasInterlude, true), (\.waiting, true), (\.modalOpen, true),
      (\.importing, true), (\.hasError, true),
    ]
    for (key, value) in blockers {
      var state = ready
      state[keyPath: key] = value
      check(!state.canHide, "Each blocking state independently denies hiding")
    }
    for (key, value) in blockers where key != \.messageVisible && key != \.waiting {
      var state = ready
      state[keyPath: key] = value
      check(!state.canOfferHide, "The toolbar stays stable only for settled, eligible pages")
    }
    var waiting = ready
    waiting.waiting = true
    check(!waiting.canHide, "A waiting page cannot pause the clock by hiding")
    check(
      waiting.canOfferHide,
      "A transient wait must not disable the hide control and make it blink")
    var emptyMessage = ready
    emptyMessage.messageVisible = false
    check(!emptyMessage.canHide, "No visible message layer means nothing to hide")
    check(
      emptyMessage.canOfferHide,
      "A momentarily empty message layer must not flicker the hide control")

    for hidden in [false, true] {
      for fast in [false, true] {
        for auto in [false, true] {
          for blocked in [false, true] {
            for advances in [false, true] {
              let intent = ReadingInputPolicy.nextIntent(
                interfaceHidden: hidden, fastForward: fast, autoPlay: auto, blocked: blocked,
                canAdvance: advances)
              let expected: ReadingInputPolicy.Intent =
                blocked
                ? .none
                : hidden
                  ? .reveal
                  : fast ? .stopFastForward : auto ? .stopAutoPlay : advances ? .advance : .none
              check(intent == expected, "Inputs must consume reveal/stop before any advance")
            }
          }
        }
      }
    }
    let first = ReadingInputPolicy.nextIntent(
      interfaceHidden: true, fastForward: false, autoPlay: false, blocked: false, canAdvance: false)
    check(first == .reveal, "Hidden pages reveal even though advancement is gated")
    let second = ReadingInputPolicy.nextIntent(
      interfaceHidden: false, fastForward: false, autoPlay: false, blocked: false, canAdvance: true)
    check(second == .advance, "Only a separate eligible input advances after reveal")
    let autoPlaying = ReadingInputPolicy.nextIntent(
      interfaceHidden: false, fastForward: false, autoPlay: true, blocked: false, canAdvance: true)
    check(autoPlaying == .stopAutoPlay, "A tap stops auto-play instead of skipping a page")

    for playback in [false, true] {
      for hidden in [false, true] {
        check(
          ReadingInputPolicy.permitsStoryTick(
            mediaPlaybackAllowed: playback, interfaceHidden: hidden)
            == (playback && !hidden), "Hidden UI and suspended media both block story ticking")
      }
    }

    for speed in [1.0, 1.5, 2, 3, 4, 5] {
      let interval = FastForwardPolicy.intervalNanoseconds(speed: speed)
      check(
        interval <= FastForwardPolicy.baseInterval,
        "Fast-forward never waits longer than the original cadence")
      check(
        abs(Double(interval) - Double(FastForwardPolicy.baseInterval) / speed) <= 1,
        "The configured multiplier sets the interval")
    }
    check(
      FastForwardPolicy.intervalNanoseconds(speed: 0) == FastForwardPolicy.baseInterval,
      "Invalid low speed clamps to the original cadence")
    check(
      FastForwardPolicy.intervalNanoseconds(speed: 9) == 50_000_000,
      "Invalid high speed clamps to the fastest cadence")
    check(
      FastForwardPolicy.intervalNanoseconds(speed: .infinity) == FastForwardPolicy.baseInterval,
      "Non-finite speed falls back to the original cadence")

    for delay in [0.5, 1, 2, 5, 10] {
      check(
        AutoPlayPolicy.delayNanoseconds(delay: delay)
          == UInt64((delay * 1_000_000_000).rounded()),
        "Auto-play dwell time tracks the configured delay")
    }
    check(
      AutoPlayPolicy.delayNanoseconds(delay: 0)
        == UInt64(AutoPlayPolicy.range.lowerBound * 1_000_000_000),
      "Auto-play delay clamps to its lower bound")
    check(
      AutoPlayPolicy.delayNanoseconds(delay: 99)
        == UInt64(AutoPlayPolicy.range.upperBound * 1_000_000_000),
      "Auto-play delay clamps to its upper bound")
    check(
      AutoPlayPolicy.delayNanoseconds(delay: .nan)
        == UInt64(AutoPlayPolicy.defaultDelay * 1_000_000_000),
      "Non-finite auto-play delay falls back to the default")
    check(AutoPlayPolicy.range.contains(AutoPlayPolicy.defaultDelay), "Default delay is in range")

    for height in [0.0, 120, 247, 302, 720] {
      for textScale in [0.8, 1, 1.6] {
        for typeScale in [1.0, 1.5, 2.8] {
          for sizeScale in [0.8, 1, 1.25] {
            let panel = ReadingLayout.panelHeight(
              sceneHeight: height, textScale: textScale, typeScale: typeScale,
              lineSpacing: 5, dialogueScale: sizeScale)
            check(
              panel.isFinite && panel >= 0 && panel <= max(0, height - 16),
              "Reading panel stays inside the available viewport")
            if height >= 300 {
              check(
                panel - ReadingLayout.chromeHeight
                  >= ReadingLayout.minimumTextViewport(
                    textScale: textScale, typeScale: typeScale),
                "Supported landscape sizes retain at least one full large-text line")
            }
          }
        }
      }
    }
    let portraitPanel = ReadingLayout.panelHeight(
      sceneHeight: 180, availableHeight: 600, textScale: 1.6, typeScale: 2.8,
      lineSpacing: 5, dialogueScale: 1.25)
    check(
      portraitPanel - ReadingLayout.chromeHeight
        >= ReadingLayout.minimumTextViewport(textScale: 1.6, typeScale: 2.8),
      "Narrow layouts can use letterbox space for accessible text")
    for width in [440.0, 667, 1280, 1920] {
      for sizeScale in [0.8, 1, 1.25] {
        let panelWidth = ReadingLayout.panelWidth(
          sceneWidth: width, dialogueScale: sizeScale)
        check(
          panelWidth.isFinite && panelWidth > 0 && panelWidth <= width - 24,
          "Dialogue width stays inside the canvas")
      }
      if width >= 700 {
        check(
          ReadingLayout.panelWidth(sceneWidth: width, dialogueScale: 1) < width * 0.80,
          "The default dialogue box is narrower than the old near-full-width box")
      }
    }
    check(
      ReadingLayout.panelWidth(sceneWidth: 1280, dialogueScale: 1)
        == ReadingLayout.panelWidth(sceneWidth: 1280, dialogueScale: 1),
      "Dialogue geometry is a pure function of canvas and user preference")

    // Route-paged manual saves: empty slots are shared capacity on the current
    // route page while saving; occupied slots stay on their recorded page.
    check(
      SavePagePolicy.appearsOnPage(
        exists: false, recordedPage: 0, selectedPage: 1, currentRoute: 1, saving: true),
      "Empty slots appear on the heroine-route page while saving")
    check(
      !SavePagePolicy.appearsOnPage(
        exists: false, recordedPage: 0, selectedPage: 0, currentRoute: 1, saving: true),
      "Empty slots do not appear on another line while the picker is pinned")
    check(
      SavePagePolicy.appearsOnPage(
        exists: false, recordedPage: 0, selectedPage: 0, currentRoute: 0, saving: true),
      "Empty slots still appear on the common-route page")
    check(
      SavePagePolicy.appearsOnPage(
        exists: false, recordedPage: 0, selectedPage: 0, currentRoute: 1, saving: false),
      "Load mode still lists empty slots on page 0 via their recorded page")
    check(
      !SavePagePolicy.appearsOnPage(
        exists: false, recordedPage: 0, selectedPage: 1, currentRoute: 1, saving: false),
      "Load mode does not invent empty slots onto heroine pages")
    check(
      SavePagePolicy.appearsOnPage(
        exists: true, recordedPage: 1, selectedPage: 1, currentRoute: 0, saving: false),
      "Occupied heroine-route saves stay reachable when loading")
    check(
      !SavePagePolicy.appearsOnPage(
        exists: true, recordedPage: 1, selectedPage: 0, currentRoute: 0, saving: true),
      "Occupied heroine-route saves do not appear on the common page while saving")
    check(
      SavePagePolicy.canReceiveSave(exists: false, recordedPage: 0, currentRoute: 2),
      "Empty slots may receive a save from any current route")
    check(
      SavePagePolicy.canReceiveSave(exists: true, recordedPage: 2, currentRoute: 2),
      "Occupied slots may be overwritten on their own route")
    check(
      !SavePagePolicy.canReceiveSave(exists: true, recordedPage: 1, currentRoute: 2),
      "Occupied slots on another line stay locked while capacity remains")
    check(
      SavePagePolicy.canReceiveSave(
        exists: true, recordedPage: 1, currentRoute: 2, allowForeignOverwrite: true),
      "Foreign occupied slots become writable only when capacity is exhausted")

    let fullForeign: [SavePagePolicy.Occupancy] = (0..<23).map { _ in
      .init(exists: true, recordedPage: 0)
    }
    check(
      SavePagePolicy.needsForeignOverwrite(manual: fullForeign, currentRoute: 1),
      "A heroine route with every slot held by the common line needs a foreign claim")
    check(
      !SavePagePolicy.needsForeignOverwrite(
        manual: fullForeign + [.init(exists: false, recordedPage: 0)], currentRoute: 1),
      "An empty slot removes the need to claim foreign capacity")
    check(
      !SavePagePolicy.needsForeignOverwrite(
        manual: [.init(exists: true, recordedPage: 1)], currentRoute: 1),
      "An own-route occupied slot is enough writable capacity")
    check(
      SavePagePolicy.appearsOnPage(
        exists: true, recordedPage: 0, selectedPage: 1, currentRoute: 1, saving: true,
        allowForeignOverwrite: true),
      "Starved save mode lists foreign occupied slots on the pinned page")
    check(
      !SavePagePolicy.appearsOnPage(
        exists: true, recordedPage: 0, selectedPage: 1, currentRoute: 1, saving: true,
        allowForeignOverwrite: false),
      "Normal save mode still hides foreign occupied slots")
    check(
      SavePagePolicy.isForeignClaim(
        exists: true, recordedPage: 0, currentRoute: 1, allowForeignOverwrite: true),
      "Foreign claims are labeled only while the escape hatch is open")
    check(
      !SavePagePolicy.isForeignClaim(
        exists: true, recordedPage: 1, currentRoute: 1, allowForeignOverwrite: true),
      "Same-route occupied slots are never foreign claims")

    print("\(assertions) reading UI policy/layout assertions passed (no rendered UI)")
  }
}
