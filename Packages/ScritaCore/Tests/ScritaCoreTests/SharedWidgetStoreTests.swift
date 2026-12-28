import XCTest
@testable import ScritaCore

final class SharedWidgetStoreTests: XCTestCase {
    func testProvisioningProfileParserExtractsCMSWrappedEntitlements() {
        let plistXML = """
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
        <plist version="1.0">
        <dict>
            <key>Entitlements</key>
            <dict>
                <key>application-identifier</key>
                <string>ABCDE12345.com.vendor.scrita</string>
                <key>com.apple.security.application-groups</key>
                <array>
                    <string>group.com.vendor.shared</string>
                    <string>group.com.vendor.*</string>
                    <string>group.com.vendor.shared</string>
                </array>
            </dict>
        </dict>
        </plist>
        """
        var cmsData = Data([0x30, 0x82, 0x01, 0x00, 0x06, 0x09])
        cmsData.append(Data(plistXML.utf8))
        cmsData.append(Data([0xA0, 0x82, 0x02, 0x00, 0x00, 0xFF]))

        let groups = ProvisioningProfileParser.extractAppGroups(from: cmsData)
        XCTAssertEqual(groups, ["group.com.vendor.shared", "group.com.vendor.*"])
        XCTAssertEqual(ProvisioningProfileParser.extractApplicationIdentifier(from: cmsData), "ABCDE12345.com.vendor.scrita")
    }

    func testProvisioningProfileParserHandlesMissingAndMalformedData() {
        let noGroupsXML = """
        <?xml version="1.0" encoding="UTF-8"?>
        <plist version="1.0"><dict><key>Entitlements</key><dict></dict></dict></plist>
        """
        XCTAssertEqual(ProvisioningProfileParser.extractAppGroups(from: Data(noGroupsXML.utf8)), [])
        XCTAssertNil(ProvisioningProfileParser.extractApplicationIdentifier(from: Data(noGroupsXML.utf8)))
        XCTAssertEqual(ProvisioningProfileParser.extractAppGroups(from: Data("not a plist".utf8)), [])
    }

    func testBundleIDDerivationAndCandidatePriority() {
        XCTAssertEqual(ProvisioningProfileParser.deriveMainBundleID(from: "com.vendor.scrita.Widget"), "com.vendor.scrita")
        XCTAssertEqual(ProvisioningProfileParser.deriveMainBundleID(from: "com.vendor.scrita.widget"), "com.vendor.scrita")
        XCTAssertEqual(ProvisioningProfileParser.deriveMainBundleID(from: "com.vendor.scrita"), "com.vendor.scrita")

        let candidates = ProvisioningProfileParser.candidateGroupIDs(
            mainBundleID: "com.vendor.scrita",
            infoPlistGroupID: "group.info.scrita",
            profileGroups: ["group.explicit.one", "group.*"],
            customGroupID: " group.custom.first "
        )
        XCTAssertEqual(candidates.first, "group.custom.first")
        XCTAssertEqual(candidates[1], "group.info.scrita")
        XCTAssertTrue(candidates.contains("group.explicit.one"))
        XCTAssertTrue(candidates.contains("group.com.vendor.scrita"))
        XCTAssertTrue(candidates.contains("group.com.liueggy.scrita"))
        XCTAssertFalse(candidates.contains(where: { $0.contains("*") }))
    }

    func testSharedWidgetStorageRoundTripAndPruning() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("scrita-widget-store-test-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let storage = SharedWidgetStorage(baseDirectory: tempDir)
        let keptId = "11111111-1111-1111-1111-111111111111"
        let staleId = "template:旧模板"

        let descriptors = [
            SharedWidgetDescriptor(
                id: keptId,
                name: "测试组件",
                category: "工具",
                code: "new ListWidget()",
                widgetParameter: "tokyo",
                preferredFamily: .medium,
                allowLiveNetwork: false
            )
        ]
        let catalog = SharedWidgetCatalog(widgets: descriptors)
        try storage.saveCatalog(catalog)
        XCTAssertEqual(storage.loadCatalog()?.widgets.count, 1)
        XCTAssertEqual(storage.loadCatalog()?.widgets.first?.id, keptId)

        let state = SharedWidgetState(files: ["count.json": "3"], kv: ["mode": "flat"])
        try storage.saveState(state, for: keptId)
        try storage.saveState(SharedWidgetState(files: ["x": "1"]), for: staleId)
        XCTAssertEqual(storage.loadState(for: keptId).files["count.json"], "3")
        XCTAssertEqual(storage.loadState(for: "missing-id").files, [:])

        let widget = RenderedWidget(children: [.text(WidgetTextNode(text: "OK"))])
        let snapshot = SharedWidgetSnapshot(widget: widget, canvases: [:], family: .medium, isDark: true)
        try storage.saveSnapshot(snapshot, widgetId: keptId, family: .medium, isDark: true)
        try storage.saveSnapshot(snapshot, widgetId: staleId, family: .small, isDark: false)

        let loadedSnap = storage.loadSnapshot(widgetId: keptId, family: .medium, isDark: true)
        XCTAssertEqual(loadedSnap?.widget.children.count, 1)
        XCTAssertEqual(loadedSnap?.isDark, true)

        storage.pruneDeletedWidgets(keeping: [keptId])
        XCTAssertEqual(storage.loadState(for: keptId).files["count.json"], "3")
        XCTAssertEqual(storage.loadState(for: staleId).files, [:])
        XCTAssertNotNil(storage.loadSnapshot(widgetId: keptId, family: .medium, isDark: true))
        XCTAssertNil(storage.loadSnapshot(widgetId: staleId, family: .small, isDark: false))

        XCTAssertGreaterThanOrEqual(SharedWidgetDescriptor.builtInFallbackDescriptors().count, 8)
    }
}
