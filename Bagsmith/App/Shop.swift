import StoreKit
import SwiftUI

/// One purchase unlocks everything for good.
@MainActor @Observable final class Shop {
    static let id = "com.ceude.bagsmith.full"
    private(set) var product: Product?
    #if DEBUG
    private(set) var unlocked = Demo.owner || UserDefaults.standard.bool(forKey: "full")
    #else
    private(set) var unlocked = UserDefaults.standard.bool(forKey: "full")
    #endif
    private(set) var busy = false
    var note: String?
    @ObservationIgnored private var updates: Task<Void, Never>?

    init() {
        updates = Task { [weak self] in
            for await r in Transaction.updates { if case .verified(let t) = r { await t.finish() }; await self?.refresh() }
        }
        Task { await refresh(); await load() }
    }

    func load() async { if product == nil { product = try? await Product.products(for: [Self.id]).first } }

    func refresh() async {
        var has = false
        for await r in Transaction.currentEntitlements { if case .verified(let t) = r, t.productID == Self.id, t.revocationDate == nil { has = true } }
        set(has)
    }
    private func set(_ on: Bool) {
        #if DEBUG
        if Demo.owner { return }
        #endif
        UserDefaults.standard.set(on, forKey: "full")
        if on != unlocked { withAnimation(Theme.spring) { unlocked = on } }
    }

    func buy() async {
        note = nil; busy = true
        defer { busy = false }
        await load()
        guard let product else { note = loc("pay.unavailable"); return }
        do {
            switch try await product.purchase() {
            case .success(let r):
                guard case .verified(let t) = r else { note = loc("pay.failed"); return }
                await t.finish(); set(true); Haptic.done()
            case .pending: note = loc("pay.pending")
            case .userCancelled: break
            @unknown default: break
            }
        } catch { note = loc("pay.failed") }
    }

    func restore() async {
        note = nil; busy = true
        defer { busy = false }
        try? await AppStore.sync()
        await refresh()
        if unlocked { Haptic.done() } else { note = loc("pay.nothing") }
    }

    func can(_ p: PatternID) -> Bool { unlocked || Catalog.info(p).free }

    #if DEBUG
    func demo(_ on: Bool) { unlocked = on }
    #endif
}
