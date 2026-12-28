// swift-tools-version: 5.10
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription

let package = Package(
    name: "A1AppSDK",
    platforms: [
           .iOS(.v15), // Adjust platform version as needed
           .macOS(.v12),
       ],
    products: [
        // Products define the executables and libraries a package produces, making them visible to other packages.
        .library(
            name: "A1AppSDK",
            targets: ["A1AppSDK"]),
    ],
    dependencies: [
        .package(url: "https://github.com/Alamofire/Alamofire.git", exact: "5.12.2"),
        .package(url: "https://github.com/firebase/firebase-ios-sdk.git", exact: "13.3.0"),
        /// 19.1.0 has the arm64e fix.
        .package(url: "https://github.com/meta/facebook-ios-sdk.git", exact: "19.1.0"),
        .package(url: "https://github.com/appmetrica/appmetrica-sdk-ios", exact: "7.1.0"),
        .package(url: "https://github.com/googleads/swift-package-manager-google-mobile-ads.git", exact: "13.13.0"),
        /// Pinned so every app gets the UMP 3 API ConsentManager uses (Google Mobile Ads allows 1.1.0..<4.0.0).
        .package(url: "https://github.com/googleads/swift-package-manager-google-user-messaging-platform.git", exact: "3.1.0"),
        .package(url: "https://github.com/BeauNouvelle/ShimmerSwift", exact: "2.2.0"),
        .package(url: "https://github.com/microsoft/clarity-apps", exact: "4.1.2"),
        .package(url: "https://github.com/intercom/intercom-ios-sp", exact: "19.14.1"),
        .package(url: "https://github.com/adaptyteam/AdaptySDK-iOS.git", exact: "4.3.2")
    ],
    targets: [
        // Targets are the basic building blocks of a package, defining a module or a test suite.
        // Targets can depend on other targets in this package and products from dependencies.
        .target(
            name: "A1AppSDK",
            dependencies: [
// MARK: - Alamofire
                "Alamofire",
// MARK: - Firebase
                .product(name: "FirebaseAnalytics", package: "firebase-ios-sdk"),
                .product(name: "FirebaseAuth", package: "firebase-ios-sdk"),
                .product(name: "FirebaseAppCheck", package: "firebase-ios-sdk"),
                .product(name: "FirebaseAppDistribution-Beta", package: "firebase-ios-sdk"),
                .product(name: "FirebaseCrashlytics", package: "firebase-ios-sdk"),
                .product(name: "FirebaseDatabase", package: "firebase-ios-sdk"),
                .product(name: "FirebaseFirestore", package: "firebase-ios-sdk"),
                .product(name: "FirebaseFunctions", package: "firebase-ios-sdk"),
                .product(name: "FirebaseInAppMessaging-Beta", package: "firebase-ios-sdk"),
                .product(name: "FirebaseInstallations", package: "firebase-ios-sdk"),
                .product(name: "FirebaseMessaging", package: "firebase-ios-sdk"),
                .product(name: "FirebasePerformance", package: "firebase-ios-sdk"),
                .product(name: "FirebaseRemoteConfig", package: "firebase-ios-sdk"),
                .product(name: "FirebaseStorage", package: "firebase-ios-sdk"),
                .product(name: "FirebaseAILogic", package: "firebase-ios-sdk"),
// MARK: - Facebook
                .product(name: "FacebookCore", package: "facebook-ios-sdk"),
                .product(name: "FacebookLogin", package: "facebook-ios-sdk"),
                .product(name: "FacebookAEM", package: "facebook-ios-sdk"),
                .product(name: "FacebookBasics", package: "facebook-ios-sdk"),
                
                // MARK: - Appmetrica.
                .product(name: "AppMetricaCore", package: "appmetrica-sdk-ios"),
                .product(name: "AppMetricaCrashes", package: "appmetrica-sdk-ios"),
                
                // MARK: - Intercom.
                .product(name: "Intercom", package: "intercom-ios-sp"),
                
                // MARK: - Google Mobile Ads.
                .product(name: "GoogleMobileAds", package: "swift-package-manager-google-mobile-ads"),
                .product(name: "GoogleUserMessagingPlatform", package: "swift-package-manager-google-user-messaging-platform"),
                
                // MARK: - Shimmer Swift.
                .product(name: "ShimmerSwift", package: "ShimmerSwift"),
                
                // MARK: - Clarity.
                .product(name: "Clarity", package: "clarity-apps"),
                
                // MARK: - Adapty.
                .product(name: "Adapty", package: "AdaptySDK-iOS"),
                .product(name: "AdaptyUI", package: "AdaptySDK-iOS"),
                
            ], path: "Sources"),
    ]
)


/*
 
 
 
 */
