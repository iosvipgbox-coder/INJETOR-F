import Foundation

@main
enum WorseQueryPolicyTests {
    static func main() {
        func route(_ major: Int, _ minor: Int, _ patch: Int) -> Bool {
            ExploitSupportPolicy.prefersWorseQuery(major: major, minor: minor, patch: patch)
        }
        func launch(_ major: Int, _ minor: Int, _ patch: Int, _ build: String = "") -> Bool {
            ExploitSupportPolicy.isSupported(major: major, minor: minor, patch: patch, build: build)
        }

        // Older supported systems remain on their existing backend.
        precondition(launch(17, 7, 1) && !route(17, 7, 1))
        precondition(launch(18, 7, 1) && !route(18, 7, 1))
        precondition(launch(18, 7, 2) && launch(18, 7, 9))
        precondition(!launch(18, 7, 10))
        precondition(launch(16, 7, 0))

        // Every version through the declared iOS 26.7.2 ceiling is supported.
        precondition(launch(26, 0, 0) && !route(26, 0, 0))
        precondition(launch(26, 6, 1) && !route(26, 6, 1))
        precondition(launch(26, 6, 2) && route(26, 6, 2))
        precondition(launch(26, 7, 0) && !route(26, 7, 0))
        precondition(launch(26, 7, 1) && !route(26, 7, 1))
        precondition(launch(26, 7, 2) && route(26, 7, 2))
        precondition(!launch(26, 7, 3) && !launch(26, 8, 0))

        // iOS 27 support is version-based across 27.0–27.3.1, independent of build.
        precondition(route(27, 0, 0) && launch(27, 0, 0, "24A437"))
        precondition(route(27, 0, 0) && launch(27, 0, 0, "OTHER-BUILD"))
        precondition(route(27, 1, 0) && launch(27, 1, 0, "OTHER-BUILD"))
        precondition(route(27, 2, 1) && route(27, 2, 2))
        precondition(route(27, 3, 0) && launch(27, 3, 0, "24C5037i"))
        precondition(route(27, 3, 0) && launch(27, 3, 0, "24C5049f"))
        precondition(route(27, 3, 1) && launch(27, 3, 1, "OTHER-BUILD"))
        precondition(!route(27, 3, 2) && !launch(27, 3, 2, "OTHER-BUILD"))
        precondition(!route(27, 4, 0) && !launch(27, 4, 0))
        precondition(!route(28, 0, 0))
        precondition(!route(27, -1, 0) && !route(27, 0, -1))

        let root = "/var/mobile/Containers/Data/Application/12345678-1234-1234-1234-123456789ABC"
        let ff = "com.dts.freefireth"
        func grant(_ path: String, _ bundleID: String?) -> Bool {
            ExploitSupportPolicy.allowsIOS273GameGrant(bundleID: bundleID, path: path)
        }
        precondition(grant(root, ff))
        precondition(grant("/private" + root, ff))
        precondition(grant(root + "/", ff))
        precondition(!grant(root, nil) && !grant(root, "com.apple.mobilesafari"))
        precondition(!grant(root + "/Documents", ff))
        precondition(!grant(root + "/../", ff))
        precondition(!grant(root + "/./", ff))
        precondition(!grant("/var/mobile/Containers/Data/Application", ff))
        precondition(!grant("/var/mobile/Containers/Data/Application/not-a-uuid", ff))
        precondition(!grant("/var/mobile/Containers/Shared/AppGroup/12345678-1234-1234-1234-123456789ABC", ff))
        precondition(!grant(root + "\u{0}", ff))
        precondition(ExploitSupportPolicy.applicationContainerRoot(for: root + "/Documents/file") == root)
        precondition(ExploitSupportPolicy.applicationContainerRoot(for: "/private" + root + "/Documents") == root)
        precondition(ExploitSupportPolicy.applicationContainerRoot(for: root + "/../Documents") == nil)
        print("PASS: version ranges, build-independent iOS 27 support, game scope, and path rejection")
    }
}
