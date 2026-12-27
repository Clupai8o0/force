import Foundation
import Observation

@MainActor @Observable
public final class Till
{
    public enum Product: String, CaseIterable, Sendable
    {
        case month, pack

        public var id: String { "com.clupai.force.engine." + rawValue }
    }

    public struct Purchase: Hashable, Sendable
    {
        public let product: Product
        public let number: String

        public init(_ product: Product, _ number: String)
        {
            self.product = product
            self.number = number
        }
    }

    public enum Bought: Sendable
    {
        case purchase(Purchase), cancelled, waiting, unverified
    }

    @MainActor public struct Store
    {
        public let prices: () async throws -> [Product: String]
        public let buy: (Product, UUID) async throws -> Bought
        public let unfinished: () async -> [Purchase]
        public let runningMonth: () async -> [Purchase]
        public let finish: (Purchase) async -> Void
        public let restore: () async throws -> Void

        public init(prices: @escaping () async throws -> [Product: String],
                    buy: @escaping (Product, UUID) async throws -> Bought,
                    unfinished: @escaping () async -> [Purchase], runningMonth: @escaping () async -> [Purchase],
                    finish: @escaping (Purchase) async -> Void, restore: @escaping () async throws -> Void)
        {
            self.prices = prices
            self.buy = buy
            self.unfinished = unfinished
            self.runningMonth = runningMonth
            self.finish = finish
            self.restore = restore
        }
    }

    public enum Action: Equatable, Sendable
    {
        case prices, month, pack, restore, refresh
    }

    public enum Problem: CaseIterable, Sendable
    {
        case waiting, store, down, none, other, over, out, empty

        public var words: String {
            switch self {
            case .waiting: return "Apple is waiting for a yes. Your asks come once it has one."
            case .store: return "The App Store couldn't do that."
            case .down: return "Bought. Force's server couldn't be reached, so your asks come the next time you open the app."
            case .none: return "Bought, but Apple hasn't told Force's server yet. Your asks come the next time you open the app."
            case .other: return "That was bought with another sign-in. Sign in with that address to use it."
            case .over: return "That purchase is over."
            case .out: return "Sign in again to use what you bought."
            case .empty: return "There was nothing to restore."
            }
        }
    }

    public private(set) var paid: Server.Paid?
    public private(set) var failed = false
    public private(set) var signedOut = false
    public private(set) var prices: [Product: String] = [:]
    public private(set) var busy = false
    public private(set) var action: Action?
    public private(set) var problem: Problem?
    public private(set) var problemAt: Action?
    public private(set) var counted = 0
    @ObservationIgnored private let server: Server
    @ObservationIgnored private let store: Store
    @ObservationIgnored private let token: () -> String?
    @ObservationIgnored private let available: () -> Void
    @ObservationIgnored private var generation = 0
    @ObservationIgnored private var events: [Event] = []
    @ObservationIgnored private var work: Task<Void, Never>?
    // The App Store can leave a purchase out of `unfinished` for a while after it was made. So it is kept here as well.
    @ObservationIgnored private var kept: [Purchase] = []
    // Just signed in. The server can know the month and not its number: deleting an account takes the number away.
    @ObservationIgnored private var newly = false
    // What the words on screen are about, when they are about one purchase.
    @ObservationIgnored private var troubled: Purchase?

    private enum Event
    {
        case refresh, update, prices, buy(Product, UUID), restore
    }

    public init(_ server: Server, store: Store, token: @escaping () -> String?, available: @escaping () -> Void = {})
    {
        self.server = server
        self.store = store
        self.token = token
        self.available = available
    }

    @discardableResult public func accountChanged() -> Task<Void, Never>?
    {
        generation += 1
        newly = true
        paid = nil
        failed = false
        signedOut = false
        problem = nil
        problemAt = nil
        troubled = nil
        // Queued taps belonged to the old sign-in. Its request in flight must land before the next one starts.
        events.removeAll()
        return refresh()
    }

    @discardableResult public func refresh() -> Task<Void, Never>?
    {
        guard token() != nil else {
            return nil
        }
        return enqueue(.refresh)
    }

    @discardableResult public func updated(_ purchase: Purchase) -> Task<Void, Never>?
    {
        keep(purchase)
        guard token() != nil else {
            return nil
        }
        return enqueue(.update)
    }

    @discardableResult public func loadPrices() -> Task<Void, Never>?
    {
        guard token() != nil else {
            return nil
        }
        return enqueue(.prices)
    }

    /// Buying asks opened. What a tap there ended with last time is old. A purchase still to be counted is not.
    public func opened()
    {
        if !busy, [.waiting, .store, .over, .empty].contains(problem) {
            problem = nil
            problemAt = nil
            troubled = nil
        }
    }

    @discardableResult public func buy(_ product: Product) -> Task<Void, Never>?
    {
        guard !busy, token() != nil, !signedOut, let paid, !paid.free, let buyer = paid.buyer,
              prices[product] != nil, (product == .month ? paid.monthSize : paid.packSize) > 0,
              product != .month || paid.until == nil else {
            return nil
        }
        return enqueue(.buy(product, buyer))
    }

    @discardableResult public func restore() -> Task<Void, Never>?
    {
        guard !busy, token() != nil else {
            return nil
        }
        return enqueue(.restore)
    }

    private func enqueue(_ event: Event) -> Task<Void, Never>
    {
        events.append(event)
        if let work {
            return work
        }
        busy = true
        let task = Task {
            while !events.isEmpty {
                let event = events.removeFirst()
                if let token = token() {
                    await run(event, token, generation)
                }
            }
            busy = false
            action = nil
            work = nil
        }
        work = task
        return task
    }

    private func current(_ token: String, _ generation: Int) -> Bool
    {
        self.token() == token && self.generation == generation
    }

    private func show(_ answer: Server.Paid)
    {
        paid = answer
        failed = false
        signedOut = false
        if answer.free || answer.month > 0 || answer.pack > 0 {
            available()
        }
    }

    private func standing(_ token: String, _ generation: Int) async
    {
        do {
            let answer = try await server.paid(token)
            guard current(token, generation) else {
                return
            }
            show(answer)
        } catch {
            guard current(token, generation) else {
                return
            }
            paid = nil
            signedOut = (error as? ModelError)?.why == "out"
            failed = !signedOut
        }
    }

    /// Whether the server gave an answer that asking again won't change.
    @discardableResult private func tell(_ purchase: Purchase, _ token: String, _ generation: Int) async -> Bool
    {
        guard current(token, generation) else {
            return false
        }
        do {
            let answer = try await server.paid(token, purchase)
            guard current(token, generation) else {
                return false
            }
            show(answer)
            counted += 1
            if action == .refresh, troubled == nil || troubled == purchase {
                troubled = nil
                problem = nil
                problemAt = nil
            }
            await finish(purchase)
            return true
        } catch {
            guard current(token, generation) else {
                return false
            }
            troubled = purchase
            problemAt = action == .restore ? .restore : (purchase.product == .month ? .month : .pack)
            switch (error as? ModelError)?.why {
            case "over":
                problem = .over
                await finish(purchase)
                return true
            case "out":
                signedOut = true
                problem = .out
            case "other":
                problem = .other
                return true
            case "none": problem = Problem.none
            default:
                problem = .down
                if action == .month || action == .pack {
                    // The server was not reached, so how it stands is not known now. Buying asks offers `Try again`.
                    paid = nil
                    failed = true
                }
            }
            return false
        }
    }

    private func finish(_ purchase: Purchase) async
    {
        kept.removeAll { $0 == purchase }
        await store.finish(purchase)
    }

    private func keep(_ purchase: Purchase)
    {
        if !kept.contains(purchase) {
            kept.append(purchase)
        }
    }

    private func again(_ token: String, _ generation: Int) async -> Int
    {
        await store.unfinished().forEach(keep)
        guard current(token, generation) else {
            return 0
        }
        var told = Set<Purchase>()
        for purchase in kept where told.insert(purchase).inserted {
            await tell(purchase, token, generation)
        }
        if current(token, generation), let paid, !paid.free, paid.until == nil || newly || action == .restore {
            let running = await store.runningMonth()
            var settled = true
            for purchase in running where purchase.product == .month && told.insert(purchase).inserted {
                settled = await tell(purchase, token, generation) && settled
            }
            if current(token, generation), settled {
                newly = false
            }
        }
        return told.count
    }

    private func run(_ event: Event, _ token: String, _ generation: Int) async
    {
        // Only a tap takes the last one's words away. The app comes to the front again as Apple's sheet closes, and that
        // look must not wipe what the sheet ended with.
        switch event {
        case .buy, .restore:
            problem = nil
            problemAt = nil
            troubled = nil
        default: break
        }
        switch event {
        case .refresh:
            action = .refresh
            await standing(token, generation)
            if !signedOut {
                _ = await again(token, generation)
            }
        case .update:
            // All that is in hand, each once. One that a look has finished meanwhile is not in it any more.
            action = .refresh
            for purchase in kept {
                await tell(purchase, token, generation)
            }
        case .prices:
            action = .prices
            do {
                let prices = try await store.prices()
                if current(token, generation) {
                    self.prices = prices
                }
            } catch {
                if current(token, generation) {
                    prices = [:]
                }
            }
        case .buy(let product, let buyer):
            action = product == .month ? .month : .pack
            do {
                let bought = try await store.buy(product, buyer)
                if case .purchase(let purchase) = bought {
                    keep(purchase)
                }
                guard current(token, generation) else {
                    return
                }
                switch bought {
                case .purchase(let purchase): await tell(purchase, token, generation)
                case .waiting: problem = .waiting
                case .cancelled: break
                case .unverified: problem = .store
                }
            } catch {
                if current(token, generation) {
                    problem = .store
                }
            }
        case .restore:
            action = .restore
            do {
                try await store.restore()
                guard current(token, generation) else {
                    return
                }
                await standing(token, generation)
                guard current(token, generation) else {
                    return
                }
                if signedOut {
                    problem = .out
                } else if await again(token, generation) == 0, current(token, generation), !failed {
                    problem = .empty
                }
            } catch is CancellationError {
                // Closing Apple's box is not a fault.
            } catch {
                if current(token, generation) {
                    problem = .store
                }
            }
        }
        if current(token, generation), problem != nil, action != .prices, action != .refresh {
            problemAt = action
        }
    }
}
