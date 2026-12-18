import XCTest
@testable import DaydreamHub

final class PinyinInputTests: XCTestCase {
    private let sample = """
    # comment
    ni\t你
    ni\t呢
    hao\t好
    nihao\t你好
    nihao\t你好
    wo\t我
    zhongguo\t中国
    bad line
    \t空
    """

    private func lookup(_ raw: String, limit: Int = 5) -> [String] {
        let map = PinyinInput.parse(sample)
        return PinyinInput.candidates(for: raw, limit: limit, map: map, sortedKeys: map.keys.sorted())
    }

    func testNormalization() {
        XCTAssertEqual(PinyinInput.normalizedKey(" Ni'Hao "), "nihao")
        XCTAssertEqual(PinyinInput.normalizedKey("nǐhǎo"), "nihao")
        XCTAssertEqual(PinyinInput.normalizedKey("lü"), "lv")
        XCTAssertEqual(PinyinInput.normalizedKey("123 ,"), "")
    }

    func testParseSkipsCommentsMalformedAndDuplicates() {
        let map = PinyinInput.parse(sample)
        XCTAssertEqual(map["nihao"], ["你好"])
        XCTAssertEqual(map["ni"], ["你", "呢"])
        XCTAssertNil(map["bad line"])
        XCTAssertEqual(map.count, 5)
    }

    func testExactThenPrefixThenCompose() {
        XCTAssertEqual(lookup("ni", limit: 5), ["你", "呢", "你好"])
        XCTAssertEqual(lookup("nihao"), ["你好"])
        XCTAssertEqual(lookup("woni").first, "我你")
    }

    func testLimitAndEmpty() {
        XCTAssertEqual(lookup("ni", limit: 1), ["你"])
        XCTAssertTrue(lookup("ni", limit: 0).isEmpty)
        XCTAssertTrue(lookup("").isEmpty)
        XCTAssertTrue(lookup("qqq").isEmpty)
    }

    func testBundledDictionaryCommonInput() throws {
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "pinyin-dictionary", withExtension: "tsv"))
        let map = PinyinInput.parse(try String(contentsOf: url, encoding: .utf8))
        XCTAssertGreaterThan(map.count, 50_000)
        let keys = map.keys.sorted()
        XCTAssertEqual(PinyinInput.candidates(for: "nihao", limit: 3, map: map, sortedKeys: keys).first, "你好")
        XCTAssertEqual(PinyinInput.candidates(for: "zhongguo", limit: 3, map: map, sortedKeys: keys).first, "中国")
        XCTAssertEqual(PinyinInput.candidates(for: "wo", limit: 3, map: map, sortedKeys: keys).first, "我")
    }
}
