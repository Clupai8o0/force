@testable import ForceEngineApp
import ForceEngine
import Foundation
import StoreKit
import StoreKitTest
import Testing

private final class TestBundle: NSObject
{
}

@MainActor @Suite(.serialized) struct ShopTests
{
    private func session() throws -> SKTestSession
    {
        let file = try #require(Bundle(for: TestBundle.self).url(forResource: "Force", withExtension: "storekit"))
        let session = try SKTestSession(contentsOf: file)
        session.resetToDefaultState()
        session.disableDialogs = true
        session.clearTransactions()
        return session
    }

    @Test func bothPricesComeFromTheConfiguration() async throws
    {
        let session = try session()
        defer { session.clearTransactions() }
        let products = try await Product.products(for: Till.Product.allCases.map(\.id))
        #expect(products.count == 2)
        let month = try #require(products.first { $0.id == Till.Product.month.id })
        let pack = try #require(products.first { $0.id == Till.Product.pack.id })
        #expect(month.price == Decimal(string: "4.99"))
        #expect(pack.price == Decimal(string: "2.99"))
        #expect(month.displayName == "Every month")
        #expect(pack.displayName == "A pack")
        #expect(month.type == .autoRenewable)
        #expect(pack.type == .consumable)
        let prices = try await Shop().store.prices()
        #expect(prices[.month] == month.displayPrice)
        #expect(prices[.pack] == pack.displayPrice)
    }

    @Test func aMarkedPackStaysUnfinishedUntilHandedOver() async throws
    {
        let session = try session()
        defer { session.clearTransactions() }
        let mark = UUID()
        let shop = Shop().store
        guard case .purchase(let purchase) = try await shop.buy(.pack, mark) else {
            Issue.record("Expected a verified purchase")
            return
        }
        #expect(purchase.product == .pack)
        var matched = false
        for await result in Transaction.unfinished {
            if case .verified(let transaction) = result, String(transaction.id) == purchase.number {
                #expect(transaction.appAccountToken == mark)
                matched = true
            }
        }
        #expect(matched)
        #expect(await shop.unfinished().contains(purchase))
        await shop.finish(purchase)
        #expect(await !shop.unfinished().contains(purchase))
    }

    @Test func aMonthIsFoundAsRunningEvenAfterFinish() async throws
    {
        let session = try session()
        defer { session.clearTransactions() }
        let shop = Shop().store
        guard case .purchase(let purchase) = try await shop.buy(.month, UUID()) else {
            Issue.record("Expected a verified subscription")
            return
        }
        #expect(purchase.product == .month)
        await shop.finish(purchase)
        #expect(await shop.runningMonth().contains(purchase))
    }

    @Test func askToBuyWaitsForAYes() async throws
    {
        let session = try session()
        defer { session.clearTransactions() }
        session.askToBuyEnabled = true
        let shop = Shop().store
        guard case .waiting = try await shop.buy(.pack, UUID()) else {
            Issue.record("Expected a purchase waiting for approval")
            return
        }
        #expect(await shop.unfinished().isEmpty)
    }

    @Test func countsUseTheServersNumbersAndSingularWords()
    {
        #expect(AsksLeft.words(Server.Paid(free: true)).isEmpty)
        #expect(AsksLeft.words(Server.Paid(free: false)) == ["You have no asks."])
        #expect(AsksLeft.words(Server.Paid(free: false, pack: 1)) == ["1 ask left from packs."])
        #expect(AsksLeft.words(Server.Paid(free: false, pack: 40)) == ["40 asks left from packs."])
    }
}
