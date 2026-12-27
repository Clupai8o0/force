@testable import ForceEngine
import Foundation
import Testing

@MainActor private final class TestShop
{
    var offers: [Till.Product: String] = [.month: "$4.99", .pack: "$2.99"]
    var bought: Till.Bought = .purchase(Till.Purchase(.pack, "123"))
    var unfinished: [Till.Purchase] = []
    var running: [Till.Purchase] = []
    var finished: [Till.Purchase] = []
    var marks: [UUID] = []
    var restores = 0
    var looks = 0
    var monthLooks = 0
    var failure = false
    var closed = false
    var hold = false
    private var waiting: CheckedContinuation<Void, Never>?

    var store: Till.Store {
        Till.Store(prices: {
            if self.failure {
                throw ModelError("private store text")
            }
            return self.offers
        }, buy: { _, mark in
            self.marks.append(mark)
            if self.hold {
                await withCheckedContinuation { self.waiting = $0 }
            }
            if self.failure {
                throw ModelError("private store text")
            }
            return self.bought
        }, unfinished: {
            self.looks += 1
            return self.unfinished
        }, runningMonth: {
            self.monthLooks += 1
            return self.running
        }, finish: {
            self.finished.append($0)
        }, restore: {
            self.restores += 1
            if self.closed {
                throw CancellationError()
            }
            if self.failure {
                throw ModelError("private store text")
            }
        })
    }

    func release()
    {
        hold = false
        waiting?.resume()
        waiting = nil
    }
}

private actor Count
{
    var value = 0

    func add()
    {
        value += 1
    }
}

@MainActor struct TillTests
{
    private let pack = Till.Purchase(.pack, "123")
    private let month = Till.Purchase(.month, "456")
    private let buyer = UUID(uuidString: "294EC064-596F-441F-8806-F56EC8AE5402")!
    nonisolated private static let noMonth = PaidTests.body.replacingOccurrences(of: "1790000000000", with: "null")
    nonisolated private static let noAsks = noMonth.replacingOccurrences(of: "\"month\":63", with: "\"month\":0")
        .replacingOccurrences(of: "\"pack\":40", with: "\"pack\":0")

    private func finish(_ task: Task<Void, Never>?) async throws
    {
        await (try #require(task)).value
    }

    private func until(_ ready: () -> Bool) async throws
    {
        let end = ContinuousClock.now.advanced(by: .seconds(10))
        while !ready(), ContinuousClock.now < end {
            try await Task.sleep(for: .milliseconds(2))
        }
        try #require(ready(), "The purchase did not reach the expected state")
    }

    private func till(_ fetch: ServerFetch, _ shop: TestShop) throws -> Till
    {
        Till(try #require(Server("https://force.example", fetch: fetch.fetch)), store: shop.store, token: { "made-up-token" })
    }

    @Test func nothingBoughtUntilTheServerAndTheStoreHaveAnswered() async throws
    {
        let fetch = ServerFetch([Self.noMonth])
        let shop = TestShop()
        let till = try till(fetch, shop)
        #expect(till.buy(.pack) == nil)
        try await finish(till.loadPrices())
        #expect(till.buy(.pack) == nil)
        try await finish(till.refresh())
        #expect(till.paid?.month == 63)
        #expect(shop.restores == 0)
        #expect(shop.marks.isEmpty)
    }

    @Test(arguments: [#"{"free":true}"#, Self.noMonth.replacingOccurrences(of: "\"pack\":50", with: "\"pack\":0"),
                      Self.noMonth.replacingOccurrences(of: "\"month\":100", with: "\"month\":0")])
    func freeAndZeroSizesCannotBeBought(_ body: String) async throws
    {
        let fetch = ServerFetch([body])
        let shop = TestShop()
        let till = try till(fetch, shop)
        try await finish(till.refresh())
        try await finish(till.loadPrices())
        #expect(till.buy(body.contains("\"pack\":0") ? .pack : .month) == nil)
        #expect(shop.marks.isEmpty)
    }

    @Test func aRunningMonthAndAMissingProductCannotBeBought() async throws
    {
        let fetch = ServerFetch([PaidTests.body])
        let shop = TestShop()
        shop.offers = [.month: "$4.99"]
        let till = try till(fetch, shop)
        try await finish(till.refresh())
        try await finish(till.loadPrices())
        #expect(till.buy(.month) == nil)
        #expect(till.buy(.pack) == nil)
        #expect(shop.marks.isEmpty)
    }

    @Test func aPurchaseIsMarkedAndFinishedOnlyAfterItWasCounted() async throws
    {
        let fetch = ServerFetch([Self.noMonth, PaidTests.body])
        let shop = TestShop()
        let till = try till(fetch, shop)
        try await finish(till.refresh())
        try await finish(till.loadPrices())
        await fetch.hold()
        let purchase = try #require(till.buy(.pack))
        #expect(till.busy)
        #expect(till.buy(.pack) == nil)
        #expect(till.restore() == nil)
        try await fetch.until(2)
        #expect(shop.marks == [buyer])
        #expect(shop.finished.isEmpty)
        #expect(till.counted == 0)
        await fetch.release()
        await purchase.value
        #expect(shop.finished == [pack])
        #expect(till.paid?.until != nil)
        #expect(till.problem == nil)
        #expect(till.counted == 1)
        #expect(!till.busy)
    }

    @Test(arguments: [200, 401, 403, 409, 410, 429, 500, 400, 302])
    func onlyCountedOrOverPurchasesAreFinished(_ status: Int) async throws
    {
        let shop = TestShop()
        let fetch = ServerFetch([Self.noMonth])
        let sending: Fetcher = { request in
            let body = try Models.object(#require(request.httpBody))
            if body["purchase"] != nil {
                return Reply(status: status, body: Data(PaidTests.body.utf8))
            }
            return try await fetch.fetch(request)
        }
        let server = try #require(Server("https://force.example", fetch: sending))
        let till = Till(server, store: shop.store, token: { "made-up-token" })
        try await finish(till.refresh())
        try await finish(till.loadPrices())
        try await finish(till.buy(.pack))
        #expect(shop.finished.count == (status == 200 || status == 410 ? 1 : 0))
        let expected: [Int: Till.Problem] = [401: .out, 403: .other, 409: .none, 410: .over, 429: .down, 500: .down, 400: .down, 302: .down]
        #expect(till.problem == expected[status])
        #expect(till.problemAt == (status == 200 ? nil : .pack))
        #expect(till.signedOut == (status == 401))
    }

    @Test func aTimeoutKeepsThePurchase() async throws
    {
        let shop = TestShop()
        shop.unfinished = [pack]
        let sending: Fetcher = { _ in throw URLError(.timedOut) }
        let server = try #require(Server("https://force.example", fetch: sending))
        let till = Till(server, store: shop.store, token: { "made-up-token" })
        try await finish(till.refresh())
        #expect(till.failed)
        #expect(till.paid == nil)
        #expect(till.problem == .down)
        #expect(till.problemAt == .pack)
        #expect(shop.finished.isEmpty)
    }

    // The App Store's own list of what isn't finished can be empty for a while after a purchase.
    @Test func aPurchaseNotCountedIsToldAgainThoughTheStoreDoesNotListItYet() async throws
    {
        let shop = TestShop()
        let fetch = ServerFetch([Self.noMonth, Self.noMonth, Self.noMonth, Self.noMonth])
        let up = Count()
        let sending: Fetcher = { request in
            let body = try Models.object(#require(request.httpBody))
            if body["purchase"] != nil {
                await up.add()
                if await up.value == 1 {
                    throw URLError(.timedOut)
                }
            }
            return try await fetch.fetch(request)
        }
        let server = try #require(Server("https://force.example", fetch: sending))
        let till = Till(server, store: shop.store, token: { "made-up-token" })
        try await finish(till.refresh())
        try await finish(till.loadPrices())
        try await finish(till.buy(.pack))
        #expect(till.problem == .down)
        #expect(till.failed)
        #expect(till.paid == nil)
        #expect(shop.finished.isEmpty)
        try await finish(till.refresh())
        #expect(!till.failed)
        #expect(till.problem == nil)
        #expect(shop.finished == [pack])
        #expect(await up.value == 2)
        try await finish(till.refresh())
        #expect(await up.value == 2)
    }

    @Test func aPurchaseThatCameWhileSignedOutIsToldAfterSigningInThoughTheStoreDoesNotListIt() async throws
    {
        var token: String?
        let fetch = ServerFetch([Self.noMonth, PaidTests.body])
        let shop = TestShop()
        let till = Till(try #require(Server("https://force.example", fetch: fetch.fetch)), store: shop.store, token: { token })
        #expect(till.updated(pack) == nil)
        #expect(await fetch.calls.isEmpty)
        token = "made-up-token"
        try await finish(till.accountChanged())
        #expect(shop.finished == [pack])
    }

    @Test func aPurchaseTheStoreListedOnceIsStillToldWhenItNoLongerDoes() async throws
    {
        let shop = TestShop()
        shop.unfinished = [pack]
        var up = false
        let down: Fetcher = { _ in throw URLError(.timedOut) }
        let fetch = ServerFetch([Self.noMonth, Self.noMonth])
        let sending: Fetcher = { request in
            try await (await MainActor.run { up } ? fetch.fetch : down)(request)
        }
        let till = Till(try #require(Server("https://force.example", fetch: sending)), store: shop.store, token: { "made-up-token" })
        try await finish(till.refresh())
        #expect(till.problem == .down)
        shop.unfinished = []
        up = true
        try await finish(till.refresh())
        #expect(shop.finished == [pack])
        #expect(till.problem == nil)
    }

    @Test func oneCountedPurchaseDoesNotHideThatAnotherWasNot() async throws
    {
        let shop = TestShop()
        let second = Till.Purchase(.pack, "124")
        shop.unfinished = [pack, second]
        let fetch = ServerFetch([Self.noMonth, Self.noMonth])
        let sending: Fetcher = { request in
            let body = try Models.object(#require(request.httpBody))
            if body["purchase"] as? String == "123" {
                return Reply(status: 500, body: Data())
            }
            return try await fetch.fetch(request)
        }
        let till = Till(try #require(Server("https://force.example", fetch: sending)), store: shop.store, token: { "made-up-token" })
        try await finish(till.refresh())
        #expect(shop.finished == [second])
        #expect(till.problem == .down)
    }

    @Test func onePurchaseSentByTheStoreTellsEveryOneInHandOnceAndNoneTwice() async throws
    {
        let shop = TestShop()
        let second = Till.Purchase(.pack, "124")
        let fetch = ServerFetch(Array(repeating: Self.noMonth, count: 6))
        let till = try till(fetch, shop)
        // Both arrive before the look is over, and the look tells both.
        let look = till.refresh()
        till.updated(pack)
        till.updated(second)
        try await finish(look)
        #expect(shop.finished == [pack, second])
        #expect(await fetch.calls.count == 3)
        #expect(till.problem == nil)
    }

    @Test func anEarlierUncountedPurchaseIsToldWhenTheStoreSendsAnother() async throws
    {
        let shop = TestShop()
        let second = Till.Purchase(.pack, "124")
        let tries = Count()
        let fetch = ServerFetch(Array(repeating: Self.noMonth, count: 6))
        let sending: Fetcher = { request in
            await tries.add()
            if await tries.value == 1 {
                throw URLError(.timedOut)
            }
            return try await fetch.fetch(request)
        }
        let till = Till(try #require(Server("https://force.example", fetch: sending)), store: shop.store, token: { "made-up-token" })
        try await finish(till.updated(pack))
        #expect(till.problem == .down)
        try await finish(till.updated(second))
        #expect(shop.finished == [pack, second])
        #expect(till.problem == nil)
    }

    @Test func aRunningMonthTheServerKnowsIsToldAfterSigningInAndAtRestoreOnly() async throws
    {
        let fetch = ServerFetch(Array(repeating: PaidTests.body, count: 8))
        let shop = TestShop()
        shop.running = [month]
        let till = try till(fetch, shop)
        try await finish(till.refresh())
        #expect(await fetch.calls.count == 1)
        try await finish(till.accountChanged())
        #expect(await fetch.calls.count == 3)
        try await finish(till.refresh())
        #expect(await fetch.calls.count == 4)
        try await finish(till.restore())
        #expect(await fetch.calls.count == 6)
        #expect(till.problem == nil)
    }

    @Test func aRunningMonthNotHeardAfterSigningInIsToldAgainAtTheNextLook() async throws
    {
        let fetch = ServerFetch(Array(repeating: PaidTests.body, count: 8))
        let shop = TestShop()
        shop.running = [month]
        let tries = Count()
        let sending: Fetcher = { request in
            if try Models.object(#require(request.httpBody))["purchase"] != nil {
                await tries.add()
                if await tries.value == 1 {
                    throw URLError(.timedOut)
                }
            }
            return try await fetch.fetch(request)
        }
        let till = Till(try #require(Server("https://force.example", fetch: sending)), store: shop.store, token: { "made-up-token" })
        try await finish(till.accountChanged())
        #expect(await tries.value == 1)
        try await finish(till.refresh())
        #expect(await tries.value == 2)
        #expect(till.problem == nil)
        try await finish(till.refresh())
        #expect(await tries.value == 2)
    }

    @Test func restoreDoesNotSayNothingWhenTheServerWasNotReached() async throws
    {
        let shop = TestShop()
        let down: Fetcher = { _ in throw URLError(.timedOut) }
        let till = Till(try #require(Server("https://force.example", fetch: down)), store: shop.store, token: { "made-up-token" })
        try await finish(till.restore())
        #expect(till.failed)
        #expect(till.problem == nil)
    }

    @Test func closingApplesBoxForRestoreSaysNothingAndAsksNothing() async throws
    {
        let fetch = ServerFetch([Self.noMonth])
        let shop = TestShop()
        shop.closed = true
        let till = try till(fetch, shop)
        try await finish(till.restore())
        #expect(shop.restores == 1)
        #expect(till.problem == nil)
        #expect(await fetch.calls.isEmpty)
        #expect(!till.busy)
    }

    @Test func pricesAndBackgroundTellingKeepTheResultUnderItsPurchaseButton() async throws
    {
        let fetch = ServerFetch([Self.noMonth])
        let shop = TestShop()
        let sending: Fetcher = { request in
            let body = try Models.object(#require(request.httpBody))
            if body["purchase"] != nil {
                return Reply(status: 409, body: Data())
            }
            return try await fetch.fetch(request)
        }
        let server = try #require(Server("https://force.example", fetch: sending))
        let till = Till(server, store: shop.store, token: { "made-up-token" })
        try await finish(till.refresh())
        try await finish(till.loadPrices())
        try await finish(till.buy(.pack))
        try await finish(till.updated(pack))
        #expect(till.problem == Till.Problem.none)
        #expect(till.problemAt == .pack)
        try await finish(till.loadPrices())
        #expect(till.problem == Till.Problem.none)
        #expect(till.problemAt == .pack)
        #expect(shop.finished.isEmpty)
    }

    @Test func cancellationWaitingAndUnverifiedNeverTellOrFinish() async throws
    {
        for (result, problem) in [(Till.Bought.cancelled, nil), (.waiting, Till.Problem.waiting), (.unverified, .store)] {
            let fetch = ServerFetch([Self.noMonth])
            let shop = TestShop()
            shop.bought = result
            let till = try till(fetch, shop)
            try await finish(till.refresh())
            try await finish(till.loadPrices())
            try await finish(till.buy(.pack))
            #expect(till.problem == problem)
            #expect(await fetch.calls.count == 1)
            #expect(shop.finished.isEmpty)
        }
    }

    // Apple's sheet closing brings the app to the front, and that asks how it stands again.
    @Test func comingToTheFrontAfterApplesSheetKeepsItsWords() async throws
    {
        for result in [Till.Bought.waiting, .unverified] {
            let fetch = ServerFetch([Self.noMonth, Self.noMonth, PaidTests.body])
            let shop = TestShop()
            shop.bought = result
            let till = try till(fetch, shop)
            try await finish(till.refresh())
            try await finish(till.loadPrices())
            let buying = till.buy(.pack)
            till.refresh()
            try await finish(buying)
            #expect(till.problem != nil)
            #expect(till.problemAt == .pack)
            // The yes came later, and the App Store sent the purchase.
            try await finish(till.updated(pack))
            #expect(till.problem == nil)
            #expect(till.problemAt == nil)
            #expect(shop.finished == [pack])
        }
    }

    @Test func openingBuyingClearsOldWordsButNotAPurchaseStillToBeCounted() async throws
    {
        let shop = TestShop()
        shop.bought = .waiting
        let till = try till(ServerFetch([Self.noMonth]), shop)
        try await finish(till.refresh())
        try await finish(till.loadPrices())
        try await finish(till.buy(.pack))
        till.opened()
        #expect(till.problem == nil)
        shop.bought = .purchase(pack)
        try await finish(till.buy(.pack))
        #expect(till.problem == .down)
        till.opened()
        #expect(till.problem == .down)
        #expect(till.problemAt == .pack)
    }

    @Test func signedOutIsNotAServerThatCannotBeReachedAndNothingIsTold() async throws
    {
        let shop = TestShop()
        shop.unfinished = [pack]
        let calls = Count()
        let sending: Fetcher = { _ in
            await calls.add()
            return Reply(status: 401, body: Data())
        }
        let server = try #require(Server("https://force.example", fetch: sending))
        let till = Till(server, store: shop.store, token: { "made-up-token" })
        try await finish(till.refresh())
        #expect(till.signedOut)
        #expect(!till.failed)
        #expect(await calls.value == 1)
        try await finish(till.restore())
        #expect(till.problem == .out)
        #expect(await calls.value == 2)
        #expect(shop.finished.isEmpty)
    }

    @Test func storeFailuresHaveOnlyTheSpecifiedWords() async throws
    {
        let fetch = ServerFetch([Self.noMonth])
        let shop = TestShop()
        let till = try till(fetch, shop)
        try await finish(till.refresh())
        try await finish(till.loadPrices())
        shop.failure = true
        try await finish(till.buy(.pack))
        #expect(till.problem?.words == "The App Store couldn't do that.")
        try await finish(till.loadPrices())
        #expect(till.prices.isEmpty)
        try await finish(till.restore())
        #expect(till.problem == .store)
        #expect(shop.finished.isEmpty)
    }

    @Test func eachOpeningSettingsSignInAndUpdateTellsAgain() async throws
    {
        let fetch = ServerFetch(Array(repeating: Self.noMonth, count: 7))
        let shop = TestShop()
        shop.unfinished = [pack]
        let till = try till(fetch, shop)
        try await finish(till.refresh())
        try await finish(till.refresh())
        try await finish(till.accountChanged())
        try await finish(till.updated(pack))
        #expect(await fetch.calls.count == 7)
        #expect(shop.finished == Array(repeating: pack, count: 4))
        #expect(shop.restores == 0)
    }

    @Test func aMissingMonthIsFoundWithoutATapAndEachPurchaseIsToldOnce() async throws
    {
        let fetch = ServerFetch([Self.noMonth, Self.noMonth, PaidTests.body])
        let shop = TestShop()
        shop.unfinished = [pack, pack]
        shop.running = [month, month, pack]
        let till = try till(fetch, shop)
        try await finish(till.refresh())
        #expect(shop.finished == [pack, month])
        #expect(await fetch.calls.count == 3)
        #expect(shop.monthLooks == 1)
        #expect(shop.restores == 0)
    }

    @Test func aMonthAlreadyKnownIsNotToldAgainFromEntitlements() async throws
    {
        let fetch = ServerFetch([PaidTests.body.replacingOccurrences(of: "63", with: "0")])
        let shop = TestShop()
        shop.running = [month]
        let till = try till(fetch, shop)
        try await finish(till.refresh())
        #expect(shop.monthLooks == 0)
        #expect(shop.finished.isEmpty)
    }

    @Test func restoreIsOnlyByItsTapAndSaysWhenThereIsNothing() async throws
    {
        let fetch = ServerFetch([Self.noMonth, Self.noMonth, Self.noMonth, PaidTests.body])
        let shop = TestShop()
        let till = try till(fetch, shop)
        try await finish(till.refresh())
        #expect(shop.restores == 0)
        try await finish(till.restore())
        #expect(shop.restores == 1)
        #expect(till.problem == .empty)
        #expect(till.problemAt == .restore)
        shop.running = [month]
        try await finish(till.restore())
        #expect(shop.restores == 2)
        #expect(till.problem == nil)
        #expect(shop.finished == [month])
    }

    @Test func tellingIsSerialEvenWhenEventsArriveTogether() async throws
    {
        let fetch = ServerFetch([Self.noMonth, Self.noMonth, Self.noMonth, Self.noMonth])
        let shop = TestShop()
        let till = try till(fetch, shop)
        try await finish(till.refresh())
        await fetch.hold()
        let first = try #require(till.updated(pack))
        try await fetch.until(2)
        let second = try #require(till.updated(month))
        let third = try #require(till.refresh())
        try await Task.sleep(for: .milliseconds(20))
        #expect(await fetch.calls.count == 2)
        #expect(shop.finished.isEmpty)
        await fetch.release()
        await first.value
        await second.value
        await third.value
        #expect(await fetch.calls.count == 4)
        #expect(shop.finished == [pack, month])
    }

    @Test(arguments: [200, 410])
    func anOldSignInsAnswerIsNeverShownOrFinished(_ status: Int) async throws
    {
        let fetch = ServerFetch([PaidTests.body], status: status)
        await fetch.hold()
        var token: String? = "first-made-up-token"
        let shop = TestShop()
        let server = try #require(Server("https://force.example", fetch: fetch.fetch))
        let till = Till(server, store: shop.store, token: { token })
        let task = try #require(till.updated(pack))
        try await fetch.until(1)
        token = nil
        #expect(till.accountChanged() == nil)
        #expect(till.paid == nil)
        await fetch.release()
        await task.value
        #expect(till.paid == nil)
        #expect(till.problem == nil)
        #expect(shop.finished.isEmpty)
        #expect(till.counted == 0)
    }

    @Test func aSignInChangeQueuesBehindTheOldRequestAndIgnoresItsCounts() async throws
    {
        let fetch = ServerFetch([PaidTests.body, Self.noAsks])
        await fetch.hold()
        var token: String? = "first-made-up-token"
        let shop = TestShop()
        var available = 0
        let server = try #require(Server("https://force.example", fetch: fetch.fetch))
        let till = Till(server, store: shop.store, token: { token }, available: { available += 1 })
        let old = try #require(till.refresh())
        try await fetch.until(1)
        token = "second-made-up-token"
        let new = try #require(till.accountChanged())
        #expect(till.paid == nil)
        #expect(await fetch.calls.count == 1)
        await fetch.release()
        await old.value
        await new.value
        #expect(till.paid?.pack == 0)
        #expect(till.paid?.month == 0)
        #expect(available == 0)
        #expect(shop.finished.isEmpty)
    }

    @Test func signingOutAndBackInWithTheSameTokenStillRejectsTheOldAnswer() async throws
    {
        let fetch = ServerFetch([PaidTests.body, Self.noAsks])
        await fetch.hold()
        var token: String? = "made-up-token"
        let shop = TestShop()
        let server = try #require(Server("https://force.example", fetch: fetch.fetch))
        let till = Till(server, store: shop.store, token: { token })
        let old = try #require(till.updated(pack))
        try await fetch.until(1)
        token = nil
        till.accountChanged()
        token = "made-up-token"
        let new = try #require(till.accountChanged())
        await fetch.release()
        await old.value
        await new.value
        #expect(shop.finished.isEmpty)
        #expect(till.counted == 0)
        #expect(till.paid?.pack == 0)
    }

    @Test func aMalformedStatusClearsOldCountsAndNeverEnablesBuying() async throws
    {
        let fetch = ServerFetch([PaidTests.body, #"{"free":false}"#])
        let shop = TestShop()
        let till = try till(fetch, shop)
        try await finish(till.refresh())
        try await finish(till.loadPrices())
        #expect(till.paid != nil)
        try await finish(till.refresh())
        #expect(till.failed)
        #expect(till.paid == nil)
        #expect(till.buy(.pack) == nil)
        #expect(shop.marks.isEmpty)
    }

    @Test func signedOutPurchasesWaitAndAClosedScreenDoesNotStopBuying() async throws
    {
        let fetch = ServerFetch([Self.noMonth, PaidTests.body])
        let shop = TestShop()
        var token: String?
        let server = try #require(Server("https://force.example", fetch: fetch.fetch))
        var till: Till? = Till(server, store: shop.store, token: { token })
        #expect(till?.refresh() == nil)
        #expect(till?.updated(pack) == nil)
        #expect(till?.restore() == nil)
        #expect(till?.loadPrices() == nil)
        #expect(shop.looks == 0)
        #expect(await fetch.calls.isEmpty)
        token = "made-up-token"
        try await finish(till?.accountChanged())
        try await finish(till?.loadPrices())
        shop.hold = true
        let purchase = try #require(till?.buy(.pack))
        try await until { shop.marks.count == 1 }
        till = nil
        shop.release()
        await purchase.value
        #expect(shop.finished == [pack])
    }

    @Test func changingSignInWhileApplesSheetIsOpenLeavesThePurchaseForLater() async throws
    {
        let fetch = ServerFetch([Self.noMonth])
        let shop = TestShop()
        var token: String? = "made-up-token"
        let server = try #require(Server("https://force.example", fetch: fetch.fetch))
        let till = Till(server, store: shop.store, token: { token })
        try await finish(till.refresh())
        try await finish(till.loadPrices())
        shop.hold = true
        let purchase = try #require(till.buy(.pack))
        try await until { shop.marks.count == 1 }
        token = nil
        till.accountChanged()
        shop.release()
        await purchase.value
        #expect(shop.finished.isEmpty)
        #expect(await fetch.calls.count == 1)
        #expect(till.problem == nil)
    }
}
