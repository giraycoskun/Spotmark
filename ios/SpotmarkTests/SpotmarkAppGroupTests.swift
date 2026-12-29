import XCTest
@testable import Spotmark

final class SpotmarkAppGroupTests: XCTestCase {
    private let canonical = "group.dev.giraycoskun.spotmark"
    private let renamed = "group.dev.giraycoskun.spotmark.ABC1234567"
    private let longer = "group.dev.giraycoskun.spotmark.ZZZ1234567"
    private let unrelated = "group.unrelated.shared"

    func testCandidateGroupsOrderCanonicalThenDerivedThenUnrelated() {
        let candidates = SpotmarkAppGroup.candidateGroups(
            configured: " \(canonical) ",
            altStoreGroups: [unrelated, renamed, renamed],
            profileGroups: [canonical, longer]
        )
        XCTAssertEqual(candidates, [canonical, renamed, longer, unrelated])
        XCTAssertEqual(
            SpotmarkAppGroup.candidateGroups(configured: canonical, altStoreGroups: [], profileGroups: []),
            [canonical]
        )
    }

    func testResolverUsesRenamedGroupWhenCanonicalIsNotGranted() {
        let altStoreChoice = SpotmarkAppGroup.resolveIdentifier(
            configured: canonical,
            altStoreGroups: [renamed],
            profileGroups: [],
            isEntitled: { $0 == renamed }
        )
        XCTAssertEqual(altStoreChoice, renamed)

        let profileChoice = SpotmarkAppGroup.resolveIdentifier(
            configured: canonical,
            altStoreGroups: [],
            profileGroups: [renamed],
            isEntitled: { $0 == renamed }
        )
        XCTAssertEqual(profileChoice, renamed)

        let derivedBeforeUnrelated = SpotmarkAppGroup.resolveIdentifier(
            configured: canonical,
            altStoreGroups: [unrelated],
            profileGroups: [renamed],
            isEntitled: { $0 == unrelated || $0 == renamed }
        )
        XCTAssertEqual(derivedBeforeUnrelated, renamed)

        let deterministic = SpotmarkAppGroup.resolveIdentifier(
            configured: canonical,
            altStoreGroups: [canonical + ".ZZZ1234567", renamed],
            profileGroups: [],
            isEntitled: { $0 != canonical }
        )
        XCTAssertEqual(deterministic, renamed)
    }

    func testResolverFallsBackToCanonicalWhenNoCandidateIsGranted() {
        let result = SpotmarkAppGroup.resolveIdentifier(
            configured: canonical,
            altStoreGroups: ["$(SPOTMARK_APP_GROUP_ID)", renamed],
            profileGroups: [renamed],
            isEntitled: { _ in false }
        )
        XCTAssertEqual(result, canonical)
    }

    func testProfileAppGroupsParsesProvisioningProfilePayload() {
        let xml = """
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
        <plist version="1.0">
        <dict>
            <key>Entitlements</key>
            <dict>
                <key>com.apple.security.application-groups</key>
                <array>
                    <string>\(renamed)</string>
                    <string>not-a-group</string>
                </array>
            </dict>
        </dict>
        </plist>
        """
        var blob = Data([0x30, 0x82, 0x01, 0x02])
        blob.append(Data("cms-prefix".utf8))
        blob.append(Data(xml.utf8))
        blob.append(Data("cms-suffix".utf8))

        XCTAssertEqual(SpotmarkAppGroup.profileAppGroups(from: blob), [renamed])
        XCTAssertTrue(SpotmarkAppGroup.profileAppGroups(from: Data("no plist here".utf8)).isEmpty)
        XCTAssertEqual(SpotmarkAppGroup.altStoreGroups(from: renamed), [renamed])
        XCTAssertEqual(SpotmarkAppGroup.altStoreGroups(from: [renamed, 42]), [renamed])
    }
}
