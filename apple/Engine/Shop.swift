import ForceEngine
import StoreKit

final class Shop
{
    private var transactions: [Till.Purchase: Transaction] = [:]

    var store: Till.Store {
        Till.Store(prices: {
            let products = try await Product.products(for: Till.Product.allCases.map(\.id))
            return Dictionary(uniqueKeysWithValues: products.compactMap { product in
                Till.Product.allCases.first { $0.id == product.id }.map { ($0, product.displayPrice) }
            })
        }, buy: { product, mark in
            guard let item = try await Product.products(for: [product.id]).first else {
                throw ModelError("bad")
            }
            switch try await item.purchase(options: [.appAccountToken(mark)]) {
            case .success(let result):
                return self.checked(result).map { .purchase($0) } ?? .unverified
            case .pending: return .waiting
            case .userCancelled: return .cancelled
            @unknown default: throw ModelError("bad")
            }
        }, unfinished: {
            var purchases: [Till.Purchase] = []
            for await result in Transaction.unfinished {
                if let purchase = self.checked(result) {
                    purchases.append(purchase)
                }
            }
            return purchases
        }, runningMonth: {
            var purchases: [Till.Purchase] = []
            for await result in Transaction.currentEntitlements {
                if case .verified(let transaction) = result, transaction.revocationDate == nil,
                   let end = transaction.expirationDate, end > .now,
                   let purchase = self.checked(result), purchase.product == .month {
                    purchases.append(purchase)
                }
            }
            return purchases
        }, finish: { purchase in
            if let transaction = self.transactions[purchase] {
                await transaction.finish()
                self.transactions.removeValue(forKey: purchase)
            }
        }, restore: {
            do {
                try await AppStore.sync()
            } catch StoreKitError.userCancelled {
                throw CancellationError()
            }
        })
    }

    private func checked(_ result: VerificationResult<Transaction>) -> Till.Purchase?
    {
        guard case .verified(let transaction) = result,
              let product = Till.Product.allCases.first(where: { $0.id == transaction.productID }) else {
            return nil
        }
        let purchase = Till.Purchase(product, String(transaction.id))
        transactions[purchase] = transaction
        return purchase
    }

    func listen(_ till: Till) async
    {
        for await result in Transaction.updates {
            if Task.isCancelled {
                return
            }
            if let purchase = checked(result) {
                till.updated(purchase)
            }
        }
    }
}
