import Foundation
import SwiftSignalKit
import TelegramCore
import TelegramPresentationData
import PromptUI
import VGCore
import VGSettingsUI

// More › Fake gifts › Stars: «Локальные звёзды» — the Stars balance this device shows instead of the
// real one (`VGStarsHooks.displayedBalance` in TelegramCore; TON is not touched). Only the number on
// screen changes: what Stars pay for is still checked by the server against the real balance.
// Restored 2026-11-01 at the owner's word: the old client had it in «Кастомизация › Сообщения»
// (`GG.fontCustomization.localStarsBalance`), the remake had lost it.

enum VGLocalStars {
    /// nil = the real balance.
    static let balance = VGSetting<Int64?>("fakeGifts.localStars", default: nil)

    static let section = VGMenuSectionID("more.fakeGifts.stars")

    private static var settingDisposable: Disposable?

    static func declare() {
        let _ = VGLocalStars.balance
    }

    /// Main thread, before `VGHookRegistry.freeze()`.
    static func register() {
        VGStarsHooks.displayedBalance.register({ _ in
            return VGLocalStars.balance.value.map { StarsAmount(value: $0, nanos: 0) }
        })
        // A balance already on screen follows the change at once.
        VGLocalStars.settingDisposable = (VGLocalStars.balance.signal
        |> distinctUntilChanged).start(next: { _ in
            VGStarsHooks.invalidate()
        })

        VGMigrations.registerGlobal(id: "fakeGifts.localStars.v1") { legacy in
            let key = "GG.fontCustomization.localStarsBalance"
            if let number = legacy.object(key) as? NSNumber {
                VGLocalStars.balance.set(max(0, number.int64Value))
            }
            legacy.removeLegacyKey(key)
        }

        VGLocalStars.registerMenu()
    }

    private static func registerMenu() {
        VGMenuRegistry.register(section: VGMenuSectionDescriptor(
            id: VGLocalStars.section,
            screen: .tab(.moreFakeGifts),
            order: 300,
            header: { VGStrings.FakeGifts.Stars.header },
            footer: { _ in VGStrings.FakeGifts.Stars.footer }
        ))
        VGMenuRegistry.register(VGMenuRow(
            id: "fakeGifts.localStars",
            section: VGLocalStars.section,
            order: 100,
            title: { VGStrings.FakeGifts.Stars.title },
            subtitle: { VGStrings.FakeGifts.Stars.info },
            icon: .bundle("Chat/Context Menu/Stars"),
            kind: .action({ context in
                VGLocalStars.edit(menuContext: context)
            }),
            searchKeywords: { [VGStrings.FakeGifts.Stars.keywords] },
            label: { context in
                guard let value = VGLocalStars.balance.value else {
                    return nil
                }
                return VGLocalStars.formatted(value, groupingSeparator: context.presentationData.dateTimeFormat.groupingSeparator)
            }
        ))
        VGMenuRegistry.register(VGMenuRow(
            id: "fakeGifts.localStars.reset",
            section: VGLocalStars.section,
            order: 200,
            title: { VGStrings.FakeGifts.Stars.reset },
            kind: .action({ _ in
                VGLocalStars.balance.set(nil)
            }),
            isVisible: { _ in VGLocalStars.balance.value != nil },
            isDestructive: true
        ))
    }

    private static func edit(menuContext: VGMenuContext) {
        let current = VGLocalStars.balance.value.map { "\($0)" }
        menuContext.present(promptController(context: menuContext.context, text: VGStrings.FakeGifts.Stars.title, subtitle: VGStrings.FakeGifts.Stars.promptText, value: current, placeholder: VGStrings.FakeGifts.Stars.placeholder, characterLimit: 32, apply: { value in
            guard let value else {
                return
            }
            VGLocalStars.balance.set(VGLocalStars.parse(value))
        }))
    }

    /// The digits of `text` as a balance, at most `Int64.max`; nil when there are none (the real
    /// balance again).
    static func parse(_ text: String) -> Int64? {
        var result: Int64?
        for scalar in text.unicodeScalars {
            guard scalar.value >= 48 && scalar.value <= 57 else {
                continue
            }
            let digit = Int64(scalar.value - 48)
            let value = result ?? 0
            if value > (Int64.max - digit) / 10 {
                return Int64.max
            }
            result = value * 10 + digit
        }
        return result
    }

    static func formatted(_ value: Int64, groupingSeparator: String) -> String {
        let digits = String(value)
        var result = ""
        for (index, character) in digits.enumerated() {
            if index > 0 && (digits.count - index) % 3 == 0 {
                result += groupingSeparator
            }
            result.append(character)
        }
        return result
    }
}
