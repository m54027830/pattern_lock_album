import Foundation
import Observation
import UIKit

nonisolated enum PurchaseConfiguration {
    static let productID = "jp.gm.patternlock.pro"
    static let specialProductID = "jp.gm.patternlock.special"
    static let productIDs: Set<String> = [productID, specialProductID]
    static let bundleID = "jp.gm.patternlock"
}

nonisolated struct LifetimeProduct: Equatable, Sendable {
    let id: String
    let displayName: String
    let displayPrice: String
    var price: Decimal? = nil
    var currencyCode: String? = nil
}

nonisolated struct SpecialOfferDiscount: Equatable, Sendable {
    let regularDisplayPrice: String
    let percent: Decimal

    init?(regular: LifetimeProduct?, special: LifetimeProduct?) {
        guard let regular, let special,
              let currency = regular.currencyCode, !currency.isEmpty, currency == special.currencyCode,
              let regularPrice = regular.price, let specialPrice = special.price,
              regularPrice > 0, specialPrice >= 0, specialPrice < regularPrice else { return nil }
        // Round down to one decimal place so the displayed saving is never overstated.
        var percentage = (regularPrice - specialPrice) / regularPrice * 100
        var rounded = Decimal()
        NSDecimalRound(&rounded, &percentage, 1, .down)
        guard rounded > 0 else { return nil }
        regularDisplayPrice = regular.displayPrice
        percent = rounded
    }

    var formattedPercentage: String {
        (percent / 100).formatted(.percent.precision(.fractionLength(0...1)))
    }
}

nonisolated struct PurchaseTransaction: Equatable, Sendable {
    let id: UInt64
    let productID: String
    let bundleID: String
    let isNonConsumable: Bool
    let revocationDate: Date?
    let expirationDate: Date?
    let isUpgraded: Bool

    var grantsUnlimited: Bool {
        PurchaseConfiguration.productIDs.contains(productID) && bundleID == PurchaseConfiguration.bundleID
            && isNonConsumable && revocationDate == nil && expirationDate == nil && !isUpgraded
    }
}

nonisolated enum PurchaseVerification: Sendable {
    case verified(PurchaseTransaction)
    case unverified(productID: String)
    var productID: String {
        switch self { case .verified(let value): value.productID; case .unverified(let id): id }
    }
    var grantsUnlimited: Bool {
        if case .verified(let transaction) = self { return transaction.grantsUnlimited }
        return false
    }
}

nonisolated enum LifetimePurchaseResult: Sendable { case success(PurchaseVerification), pending, cancelled }

@MainActor protocol LifetimePurchaseClient {
    func loadProduct(id: String) async throws -> LifetimeProduct?
    func currentEntitlements() async -> [PurchaseVerification]
    func purchase(productID: String, in scene: UIWindowScene?) async throws -> LifetimePurchaseResult
    func synchronize() async throws
    func updates() -> AsyncStream<PurchaseVerification>
    func finish(transactionID: UInt64) async
}

nonisolated enum PurchaseError: LocalizedError {
    case unavailable, unverified, noScene, offerExpired
    var errorDescription: String? {
        switch self {
        case .unavailable: String(localized: "The purchase is currently unavailable. Try again when the App Store is available.")
        case .unverified: String(localized: "The App Store purchase couldn’t be verified. Try Restore purchases.")
        case .noScene: String(localized: "Return to Private Folder and try the purchase again.")
        case .offerExpired: String(localized: "This special offer has ended. You can still unlock Pro at the regular price.")
        }
    }
}

nonisolated enum PurchaseStatus { case checking, free, unlimited }

@MainActor @Observable final class PurchaseStore {
    static let shared = PurchaseStore()
    private(set) var status = PurchaseStatus.checking
    private(set) var product: LifetimeProduct?
    private(set) var specialProduct: LifetimeProduct?
    private(set) var loadingProduct = false
    private(set) var loadingSpecialProduct = false
    private(set) var specialProductError: String?
    private(set) var isPurchasing = false
    private(set) var isRestoring = false
    private(set) var message: String?
    private(set) var error: String?
    var isUnlimited: Bool { status == .unlimited }
    var busy: Bool { isPurchasing || isRestoring }
    var specialDiscount: SpecialOfferDiscount? { SpecialOfferDiscount(regular: product, special: specialProduct) }
    let access: PurchaseAccess
    let specialOffers: SpecialOfferStore
    @ObservationIgnored private let client: any LifetimePurchaseClient
    @ObservationIgnored private var listener: Task<Void, Never>?
    @ObservationIgnored private var started = false
    @ObservationIgnored private var refreshRevision = 0

    init(client: (any LifetimePurchaseClient)? = nil, access: PurchaseAccess = .shared, specialOffers: SpecialOfferStore? = nil) {
        self.client = client ?? StoreKitPurchaseClient()
        self.access = access
        self.specialOffers = specialOffers ?? SpecialOfferStore()
        if access.isProTestingEnabled { status = .unlimited }
    }

    func start() async {
        guard !started else { return }
        started = true
        if access.isProTestingEnabled { return }
        let updates = client.updates()
        listener = Task { [weak self] in
            for await update in updates {
                guard !Task.isCancelled else { return }
                await self?.receive(update)
            }
        }
        await refreshEntitlements()
    }

    func refreshEntitlements() async {
        if access.isProTestingEnabled { return }
        refreshRevision += 1
        let revision = refreshRevision
        let entitlements = await client.currentEntitlements()
        guard revision == refreshRevision, !Task.isCancelled else { return }
        setAccess(entitlements.contains(where: \.grantsUnlimited))
        for entitlement in entitlements {
            if case .verified(let transaction) = entitlement, transaction.grantsUnlimited {
                await client.finish(transactionID: transaction.id)
            }
        }
    }

    func loadProduct() async {
        guard !loadingProduct else { return }
        loadingProduct = true
        product = nil // Never keep showing an old storefront price after a failed refresh.
        defer { loadingProduct = false }
        error = nil
        do {
            let loaded = try await client.loadProduct(id: PurchaseConfiguration.productID)
            guard loaded?.id == PurchaseConfiguration.productID else { product = nil; throw PurchaseError.unavailable }
            product = loaded
        } catch { self.error = error.localizedDescription }
    }

    func loadSpecialProduct() async {
        guard !loadingSpecialProduct else { return }
        loadingSpecialProduct = true
        specialProduct = nil
        specialProductError = nil
        defer { loadingSpecialProduct = false }
        do {
            let loaded = try await client.loadProduct(id: PurchaseConfiguration.specialProductID)
            guard loaded?.id == PurchaseConfiguration.specialProductID else { throw PurchaseError.unavailable }
            specialProduct = loaded
        } catch { specialProductError = error.localizedDescription }
    }

    @discardableResult
    func beginSpecialOffer(at now: Date = .now, calendar: Calendar = .current) -> Bool {
        guard status == .free, !busy else { return false }
        return specialOffers.begin(at: now, calendar: calendar)
    }

    func clearFeedback() { message = nil; error = nil }

    func purchase(in scene: UIWindowScene?, offer: PurchaseOffer = .standard, now: Date = .now) async {
        guard !busy, !isUnlimited else { return }
        if offer == .special, specialOffers.remainingSeconds(at: now) == 0 {
            error = PurchaseError.offerExpired.localizedDescription; return
        }
        guard (offer == .standard ? product : specialProduct) != nil else { error = PurchaseError.unavailable.localizedDescription; return }
        isPurchasing = true; message = nil; error = nil
        defer { isPurchasing = false }
        do {
            switch try await client.purchase(productID: offer.productID, in: scene) {
            case .cancelled: break
            case .pending:
                message = String(localized: "Your purchase is awaiting approval. Pro access will unlock when the App Store confirms it.")
            case .success(let verification):
                guard case .verified(let transaction) = verification, transaction.grantsUnlimited,
                      transaction.productID == offer.productID else { throw PurchaseError.unverified }
                // Grant only the signed, verified entitlement, then acknowledge delivery.
                refreshRevision += 1
                setAccess(true)
                message = String(localized: "Private Folder Pro is unlocked.")
                await client.finish(transactionID: transaction.id)
            }
        } catch { self.error = error.localizedDescription }
    }

    func restore() async {
        guard !busy else { return }
        if access.isProTestingEnabled { return }
        isRestoring = true; message = nil; error = nil
        defer { isRestoring = false }
        do {
            // This may show an Apple Account prompt; only a user action calls it.
            try await client.synchronize()
            await refreshEntitlements()
            message = isUnlimited ? String(localized: "Your one-time purchase has been restored.") : String(localized: "No Private Folder Pro purchase was found for this Apple Account.")
        } catch { self.error = error.localizedDescription }
    }

    private func receive(_ verification: PurchaseVerification) async {
        guard PurchaseConfiguration.productIDs.contains(verification.productID) else { return }
        // Rebuild from current entitlements so refunds/revocations and other
        // devices are reflected, including any remaining valid shared purchase.
        await refreshEntitlements()
        if case .verified(let transaction) = verification,
           transaction.bundleID == PurchaseConfiguration.bundleID, transaction.isNonConsumable {
            await client.finish(transactionID: transaction.id)
        }
    }

    private func setAccess(_ verifiedUnlimited: Bool) {
        access.update(isUnlimited: verifiedUnlimited)
        let unlimited = access.isUnlimited
        if unlimited && status != .unlimited {
            message = String(localized: "Private Folder Pro is unlocked.")
            error = nil
        } else if !unlimited && status == .unlimited {
            message = String(localized: "Pro access is no longer available. Your existing folders and media are kept.")
        }
        status = unlimited ? .unlimited : .free
        if unlimited { specialOffers.end() }
    }

    deinit { listener?.cancel() }
}
