import XCTest
import Foundation

// SRunClient.parse 回归测试：portal 字段时而 Int 时而 String，两种形态都要能解析。
final class SRunClientTests: XCTestCase {
    private func jsonp(_ json: String) -> Data {
        Data("jsonp(\(json))".utf8)
    }

    func testParseNumbersAsInt() throws {
        let json = "{\"error\":\"ok\",\"remain_bytes\":123456789,\"package_remain_bytes\":987654321,\"sum_bytes\":111,\"user_name\":\"202612345678\",\"products_name\":\"Student\",\"online_ip\":\"10.0.0.1\",\"online_device_total\":2}"
        let info = try SRunClient.parse(jsonp(json))
        XCTAssertEqual(info.remainBytes, 123456789)
        XCTAssertEqual(info.packageRemainBytes, 987654321)
        XCTAssertEqual(info.totalRemainBytes, 123456789 + 987654321)
        XCTAssertEqual(info.usedBytes, 111)
        XCTAssertEqual(info.deviceCount, 2)
    }

    func testParseNumbersAsString() throws {
        let json = "{\"error\":\"ok\",\"remain_bytes\":\"123456789\",\"package_remain_bytes\":\"987654321\",\"sum_bytes\":\"111\",\"user_name\":\"202612345678\",\"billing_name\":\"Fallback\",\"online_ip\":\"10.0.0.1\",\"online_device_total\":\"3\"}"
        let info = try SRunClient.parse(jsonp(json))
        XCTAssertEqual(info.remainBytes, 123456789)
        XCTAssertEqual(info.packageRemainBytes, 987654321)
        XCTAssertEqual(info.productName, "Fallback")
        XCTAssertEqual(info.deviceCount, 3)
    }

    func testParseNotOnline() {
        let data = jsonp("{\"error\":\"not_online\"}")
        XCTAssertThrowsError(try SRunClient.parse(data)) { e in
            guard case SRunError.notOnline = e else { return XCTFail("应为 notOnline，实际 \(e)") }
        }
    }

    func testParseMissingErrorField() {
        let data = jsonp("{\"remain_bytes\":1}")
        XCTAssertThrowsError(try SRunClient.parse(data)) { e in
            guard case SRunError.badResponse = e else { return XCTFail("应为 badResponse，实际 \(e)") }
        }
    }

    func testParseMissingRemainFields() {
        let data = jsonp("{\"error\":\"ok\"}")
        XCTAssertThrowsError(try SRunClient.parse(data)) { e in
            guard case SRunError.badResponse = e else { return XCTFail("应为 badResponse，实际 \(e)") }
        }
    }

    func testParseGarbage() {
        XCTAssertThrowsError(try SRunClient.parse(Data("not jsonp at all".utf8)))
    }

    func testByteFormatUnits() {
        XCTAssertTrue(ByteFormat.detail(2 * 1024 * 1024 * 1024).hasSuffix("GB"))
        XCTAssertTrue(ByteFormat.detail(512 * 1024 * 1024).hasSuffix("MB"))
        XCTAssertTrue(ByteFormat.detail(512 * 1024).hasSuffix("KB"))
    }

    func testMasked() {
        XCTAssertEqual(ByteFormat.masked("202612345678"), "2026***5678")
        XCTAssertEqual(ByteFormat.masked("abc"), "abc")
    }

    func testPortalConfig() {
        XCTAssertTrue(PortalConfig.host.hasPrefix("http://"))
        XCTAssertTrue(PortalConfig.radUserInfoPath.hasSuffix("rad_user_info"))
        XCTAssertNotNil(PortalConfig.loginURL)
    }
}
