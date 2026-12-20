import Foundation
import CoreLocation

/// 定位权限 + 逆地理 —— 对应 APK `LocResolver.java` 与 WatchActivity 的 locGranted/requestLocIfNeeded。
///
/// iOS 需要 Info.plist 的 NSLocationWhenInUseUsageDescription 才能弹授权框；
/// 车况接口返回的经纬度（CarStatus.findLatLng）在这里用 CLGeocoder 换成中文位置名，
/// 对应安卓 Geocoder.getFromLocation + LocResolver.pick。
@MainActor
final class LocationService: NSObject, CLLocationManagerDelegate {
    static let shared = LocationService()
    private let manager = CLLocationManager()
    private var authCallback: ((CLAuthorizationStatus) -> Void)?

    override init() {
        super.init()
        manager.delegate = self
    }

    var status: CLAuthorizationStatus { manager.authorizationStatus }

    var granted: Bool {
        status == .authorizedWhenInUse || status == .authorizedAlways
    }

    var statusText: String {
        switch status {
        case .authorizedAlways, .authorizedWhenInUse: return "已授权"
        case .denied, .restricted: return "已拒绝 · 去系统设置"
        case .notDetermined: return "未授权 · 点击申请"
        @unknown default: return "未知"
        }
    }

    func requestIfNeeded(completion: @escaping (CLAuthorizationStatus) -> Void) {
        authCallback = completion
        if status == .notDetermined {
            manager.requestWhenInUseAuthorization()
        } else {
            completion(status)
            authCallback = nil
        }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let s = manager.authorizationStatus
        Task { @MainActor in
            self.authCallback?(s)
            self.authCallback = nil
        }
    }

    /// 对齐 LocResolver.resolve：逆地理失败时返回「车辆位置」
    static func reverse(lat: Double, lng: Double) async throws -> String {
        let geocoder = CLGeocoder()
        let marks = try await geocoder.reverseGeocodeLocation(
            CLLocation(latitude: lat, longitude: lng))
        guard let p = marks.first else { return "车辆位置" }
        // 对齐 LocResolver.pick 的优先级：premises / featureName / thoroughfare / subLocality / locality
        let candidates = [p.areasOfInterest?.first, p.name, p.thoroughfare,
                          p.subLocality, p.locality, p.administrativeArea]
        for c in candidates {
            guard let name = c, !name.isEmpty, !isStreetNumber(name) else { continue }
            return String(name.prefix(12))
        }
        return "车辆位置"
    }

    private static func isStreetNumber(_ s: String) -> Bool {
        !s.isEmpty && s.allSatisfy { $0.isNumber || $0 == "-" || $0 == "号" }
    }
}
