//
//  AdsBanner.swift
//  A1IOSLib
//
//  Created by Mohammad Zaid on 28/11/23.
//
import GoogleMobileAds
import ShimmerSwift

/// The view handed to the app. Reports the ad's size as its intrinsic content size, so a
/// slot laid out with Auto Layout and no fixed height takes the banner's height by itself.
final class AdsBannerContainerView: UIView {
    var contentSize: CGSize = .zero {
        didSet { if contentSize != oldValue { invalidateIntrinsicContentSize() } }
    }
    override var intrinsicContentSize: CGSize { contentSize }
}

final class AdsBanner: NSObject {
    
    // MARK: - Properties

    private let isDisabled: () -> Bool
    private let request: () -> Request

    private var onOpen: (() -> Void)?
    private var onClose: (() -> Void)?
    private var onError: ((Error) -> Void)?
    private var onWillPresentScreen: (() -> Void)?
    private var onWillDismissScreen: (() -> Void)?
    private var onDidDismissScreen: (() -> Void)?

    private var bannerView: BannerView?
    private let shimmer = ShimmeringView()
    private let shimmerContentView = UIView()
    private let bannerContainer = AdsBannerContainerView()
    /// Source of the banner width. Weak: the view controller owns the banner, not the reverse.
    private weak var viewController: UIViewController?
    
    // MARK: - Initialization
    
    init(isDisabled: @escaping () -> Bool,
         request: @escaping () -> Request) {
        self.isDisabled = isDisabled
        self.request = request
        super.init()
    }

    /// Console diagnostics only. Compiled out of release builds, so the message is never built.
    private func debugLog(_ message: @autoclosure () -> String) {
        #if DEBUG
        print(message())
        #endif
    }

    // MARK: - Convenience
    
    func prepare(withAdUnitId adUnitId: String,
                 in viewController: UIViewController,
                 onOpen: (() -> Void)?,
                 onClose: (() -> Void)?,
                 onError: ((Error) -> Void)?,
                 onWillPresentScreen: (() -> Void)?,
                 onWillDismissScreen: (() -> Void)?,
                 onDidDismissScreen: (() -> Void)?) -> UIView {
        self.onOpen = onOpen
        self.onClose = onClose
        self.onError = onError
        self.onWillPresentScreen = onWillPresentScreen
        self.onWillDismissScreen = onWillDismissScreen
        self.onDidDismissScreen = onDidDismissScreen

        self.viewController = viewController

        let bannerView = BannerView()
        self.bannerView = bannerView
        bannerView.adUnitID = adUnitId
        bannerView.rootViewController = viewController
        bannerView.delegate = self

        shimmer.shimmerSpeed = 400
        bannerContainer.addSubview(shimmer)
        shimmerContentView.backgroundColor = .lightGray
        // Add the view you want shimmered to the `shimmerView`
        shimmer.contentView = shimmerContentView
        shimmer.isShimmering = true
        bannerContainer.addSubview(bannerView)

        // Sized now, before the app lays the container out, so the slot and the shimmer
        // already have the ad's height. `show()` sizes again once the view is in a window.
        applySize(adaptiveSize())
        return bannerContainer
    }

    // MARK: - Sizing

    /// Width of the window the banner lives in: correct in iPad Split View, Slide Over and
    /// Stage Manager, where the screen is wider than the app. Before the view is in a window
    /// (`viewDidLoad`), the view's own width stands in, and the screen's as a last resort so a
    /// banner is never requested at width 0.
    private func availableWidth() -> CGFloat {
        let view = viewController?.viewIfLoaded
        if let windowWidth = view?.window?.bounds.width, windowWidth > 0 { return windowWidth }
        if let viewWidth = view?.bounds.width, viewWidth > 0 { return viewWidth }
        return UIScreen.main.bounds.width
    }

    /// Google's anchored adaptive size for the available width. Must run on the main queue.
    private func adaptiveSize() -> AdSize {
        portraitAnchoredAdaptiveBanner(width: availableWidth())
    }

    /// Gives the container, the ad and the shimmer the ad's height instead of a fixed one,
    /// so the ad is neither cut off (large iPhones, iPad) nor padded (small iPhones).
    private func applySize(_ adSize: AdSize) {
        let size = cgSize(for: adSize)
        guard size.width > 0, size.height > 0 else { return }
        let bounds = CGRect(origin: .zero, size: size)
        bannerContainer.frame.size = size
        bannerContainer.contentSize = size
        bannerView?.frame = bounds
        shimmer.frame = bounds
        shimmerContentView.frame = bounds
    }
}

// MARK: - AdsBannerType

extension AdsBanner: AdsBannerType {
    func show() {
        EventManager.shared.logEvent(title: AdsKey.event_ad_banner_shown.rawValue)
        guard !isDisabled(), let bannerView = bannerView else { return }
        let adSize = adaptiveSize()
        bannerView.adSize = adSize
        applySize(adSize)
        bannerView.load(request())
    }
    
    func remove() {
        guard let bannerView = bannerView else { return }

        bannerView.delegate = nil
        bannerView.removeFromSuperview()
        self.bannerView = nil
        onClose?()
    }
    
    func updateLayout() {
        shimmer.isHidden = false
        shimmer.isShimmering = true
        guard let bannerView = bannerView else { return }
        // Width only, as before. The height and `adSize` are set in `show()` and kept for the loaded ad.
        let width = availableWidth()
        guard width > 0 else { return }
        bannerView.frame.size.width = width
        bannerContainer.frame.size.width = width
        bannerContainer.contentSize.width = width
        shimmer.frame.size.width = width
        shimmerContentView.frame.size.width = width
    }
}

// MARK: - BannerViewDelegate

extension AdsBanner: BannerViewDelegate {
    // Request lifecycle events
    func bannerViewDidRecordImpression(_ bannerView: BannerView) {
        debugLog("AdsBanner did record impression for banner ad")
        Ads.shared.emit(.impression(.banner))
    }

    func bannerViewDidRecordClick(_ bannerView: BannerView) {
        Ads.shared.emit(.clicked(.banner))
    }
    
    func bannerViewDidReceiveAd(_ bannerView: BannerView) {
        Ads.shared.emit(.loaded(.banner))
        onOpen?()
        shimmer.isHidden = true
        debugLog("AdsBanner did receive ad from: \(bannerView.responseInfo?.loadedAdNetworkResponseInfo?.adNetworkClassName ?? "not found")")
    }

    func bannerView(_ bannerView: BannerView, didFailToReceiveAdWithError error: Error) {
        EventManager.shared.logEvent(title: AdsKey.event_ad_banner_load_failed.rawValue)
        EventManager.shared.logEvent(title: AppErrorKey.event_ad_error_load_failed.rawValue, key: "error", value: error.localizedDescription)
        Ads.shared.emit(.loadFailed(.banner, error))
        onError?(error)
        shimmer.isHidden = true
    }

    // Click-Time lifecycle events
    func bannerViewWillPresentScreen(_ bannerView: BannerView) {
        EventManager.shared.logEvent(title: AdsKey.event_ad_banner_show_requested.rawValue)
        onWillPresentScreen?()
    }

    func bannerViewWillDismissScreen(_ bannerView: BannerView) {
        onWillDismissScreen?()
    }

    func bannerViewDidDismissScreen(_ bannerView: BannerView) {
        onDidDismissScreen?()
    }
}
